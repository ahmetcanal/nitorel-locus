"""Durable draft -> independent review state machine; no model/tool executor."""
import json, re, secrets, time, uuid
from task_queue import Queue, Invalid, Conflict, canonical, check_payload
from planner import plan

TERMINAL = {"draft_ready", "review_failed", "blocked", "interrupted", "cancelled"}
class Workflow:
    def __init__(self,path):
        self.q=Queue(path)
        with self.q.connect() as c:
            c.executescript("""
            CREATE TABLE IF NOT EXISTS workflows(
              id TEXT PRIMARY KEY, request_id TEXT UNIQUE NOT NULL, command TEXT NOT NULL,
              producer TEXT NOT NULL, state TEXT NOT NULL, revision INTEGER NOT NULL,
              worker TEXT, producer_worker TEXT, lease_token TEXT, lease_until REAL,
              draft TEXT, review TEXT, created REAL NOT NULL, updated REAL NOT NULL);
            CREATE TABLE IF NOT EXISTS workflow_events(
              seq INTEGER PRIMARY KEY AUTOINCREMENT, workflow_id TEXT NOT NULL,
              event TEXT NOT NULL, detail TEXT NOT NULL, created REAL NOT NULL);
            """)
    def _row(self,c,wid):
        r=c.execute("SELECT * FROM workflows WHERE id=?",(wid,)).fetchone()
        if r is None: raise Invalid("Unknown workflow")
        return r
    def _public(self,r):
        d=dict(r);d.pop("lease_token")
        for k in ("draft","review"):
            if d[k] is not None:d[k]=json.loads(d[k])
        d.update(mode="draft_only",live_verified=False)
        return d
    def _event(self,c,wid,event,detail=None):
        c.execute("INSERT INTO workflow_events(workflow_id,event,detail,created) VALUES(?,?,?,?)",
                  (wid,event,canonical(detail or {}),time.time()))
    def _transition(self,c,wid,state,event,detail=None,**fields):
        fields.update(state=state,updated=time.time())
        c.execute("UPDATE workflows SET "+",".join(k+"=?" for k in fields)+",revision=revision+1 WHERE id=?",(*fields.values(),wid))
        self._event(c,wid,event,detail)
        return self._public(self._row(c,wid))
    def _expire(self,c):
        for r in c.execute("SELECT id FROM workflows WHERE state IN ('produce_claimed','review_claimed') AND lease_until<=?",(time.time(),)).fetchall():
            self._transition(c,r["id"],"interrupted","lease_expired",lease_token=None,lease_until=None)
    def submit(self,command,request_id):
        if not isinstance(command,str) or not command.strip() or len(command)>10000:raise Invalid("Invalid command")
        if not isinstance(request_id,str) or not re.fullmatch(r"[A-Za-z0-9._:-]{8,128}",request_id):raise Invalid("Invalid request ID")
        check_payload({"command":command})
        p=plan(command)
        # Only role-routed draft intents; caller-supplied context/roles are impossible.
        if p["status"]!="proposed" or p["requires_approval"] or p["agent"] in (None,"sentinel"):
            raise Invalid("Workflow requires a single eligible producer draft intent")
        with self.q.tx() as c:
            r=c.execute("SELECT * FROM workflows WHERE request_id=?",(request_id,)).fetchone()
            if r:
                if r["command"]!=command:raise Conflict("Request ID reused")
                return self._public(r)
            wid=str(uuid.uuid4());now=time.time()
            c.execute("INSERT INTO workflows(id,request_id,command,producer,state,revision,created,updated) VALUES(?,?,?,?,?,?,?,?)",
                      (wid,request_id,command,p["agent"],"produce_queued",1,now,now))
            self._event(c,wid,"submitted",{"producer":p["agent"],"reviewer":"sentinel"})
            return self._public(self._row(c,wid))
    def get(self,wid):
        with self.q.tx() as c:
            self._expire(c);return self._public(self._row(c,wid))
    def list(self,limit=30):
        if type(limit) is not int or not 1<=limit<=100:raise Invalid("Invalid limit")
        with self.q.tx() as c:
            self._expire(c);return [self._public(r) for r in c.execute("SELECT * FROM workflows ORDER BY created DESC LIMIT ?",(limit,))]
    def events(self,wid):
        with self.q.tx() as c:
            self._expire(c);self._row(c,wid)
            return [{**dict(r),"detail":json.loads(r["detail"])} for r in c.execute("SELECT * FROM workflow_events WHERE workflow_id=? ORDER BY seq",(wid,))]
    def claim(self,wid,role,worker,lease_seconds=600):
        if not isinstance(worker,str) or not re.fullmatch(r"[A-Za-z0-9._:-]{1,80}",worker):raise Invalid("Invalid worker")
        if type(lease_seconds) is not int or not 1<=lease_seconds<=600:raise Invalid("Invalid lease")
        with self.q.tx() as c:
            self._expire(c);r=self._row(c,wid)
            if r["state"]=="produce_queued" and role==r["producer"]:stage="produce"
            elif r["state"]=="review_queued" and role=="sentinel" and worker!=r["producer_worker"]:stage="review"
            else:
                # No business mutation yet; persist any lease expiries before rejecting.
                c.commit()
                raise Conflict("Wrong role, worker or state")
            token=secrets.token_urlsafe(32)
            out=self._transition(c,wid,stage+"_claimed",stage+"_claimed",{"role":role,"worker":worker},
                                 worker=worker,lease_token=token,lease_until=time.time()+lease_seconds)
            return {**out,"lease_token":token}
    def finish(self,wid,token,result):
        if not isinstance(result,dict):raise Invalid("Result must be an object")
        check_payload(result)
        with self.q.tx() as c:
            self._expire(c);r=self._row(c,wid)
            if r["state"] not in ("produce_claimed","review_claimed") or not isinstance(token,str) or not secrets.compare_digest(r["lease_token"] or "",token):
                c.commit()
                raise Conflict("Invalid or expired claim")
            if r["state"]=="produce_claimed":
                if set(result)!={"text","limitations","evidence"} or not isinstance(result["text"],str) or not result["text"].strip():raise Invalid("Invalid producer draft")
                state="review_queued";fields={"draft":canonical(result),"producer_worker":r["worker"]}
            else:
                if set(result)!={"decision","text","limitations","evidence"} or result["decision"] not in ("pass","fail","blocked") or not isinstance(result["text"],str) or not result["text"].strip():raise Invalid("Invalid review")
                state={"pass":"draft_ready","fail":"review_failed","blocked":"blocked"}[result["decision"]]
                fields={"review":canonical(result)}
            if any(not isinstance(result[k],list) or not all(isinstance(v,str) for v in result[k]) for k in ("limitations","evidence")):raise Invalid("Evidence and limitations must be lists of strings")
            return self._transition(c,wid,state,"producer_finished" if state=="review_queued" else "review_finished",
                                    {"state":state},lease_token=None,lease_until=None,**fields)
    def cancel(self,wid,revision):
        with self.q.tx() as c:
            self._expire(c);r=self._row(c,wid)
            if type(revision) is not int or revision!=r["revision"]:
                c.commit()
                raise Conflict("Stale revision")
            if r["state"] in TERMINAL:return self._public(r)
            return self._transition(c,wid,"cancelled","cancelled",lease_token=None,lease_until=None)
