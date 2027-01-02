"""Local-only SQLite queue. Approved tasks cannot grant tools or invoke external actions."""
from contextlib import contextmanager
import hashlib, json, os, re, secrets, sqlite3, time, uuid
from pathlib import Path
from planner import plan

TERMINAL = {"preview_ready","draft_ready","cancelled","failed","interrupted"}
class Conflict(Exception): pass
class Invalid(Exception): pass

def canonical(obj):
    return json.dumps(obj, ensure_ascii=False, sort_keys=True, separators=(",", ":"))

def check_payload(value):
    x=canonical(value)
    if len(x.encode())>65536:
        raise Invalid("Payload exceeds 64 KiB")
    if re.search(r"(?i)(?:-----BEGIN (?:.* )?PRIVATE KEY-----|\bBearer\s+[A-Za-z0-9_.-]{12,}|\bsk-[A-Za-z0-9_-]{16,}|[\"']?(?:password|api[_-]?key|access[_-]?token)[\"']?\s*[:=]\s*[\"']?[A-Za-z0-9_.-]{8,})", x):
        raise Invalid("Possible credential; do not submit secrets")

class Queue:
    def __init__(self, path):
        self.path=Path(path)
        self.path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        # Do not relax existing filesystem permissions.
        if self.path.is_symlink(): raise Invalid("Symlink database prohibited")
        if not self.path.exists():
            try:
                fd=os.open(self.path,os.O_CREAT|os.O_EXCL|os.O_WRONLY|os.O_NOFOLLOW,0o600)
                os.close(fd)
            except FileExistsError: pass
        if self.path.stat().st_mode & 0o077: raise Invalid("Queue file must be private (0600)")
        with self.connect() as c:
            c.executescript("""
              PRAGMA journal_mode=WAL;
              CREATE TABLE IF NOT EXISTS tasks(
               id TEXT PRIMARY KEY, request_id TEXT UNIQUE NOT NULL,
               fingerprint TEXT NOT NULL, command TEXT NOT NULL, plan TEXT NOT NULL,
               status TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1,
               worker TEXT, lease_token TEXT, lease_until REAL,
               approval_id TEXT, result TEXT, created REAL NOT NULL, updated REAL NOT NULL);
              CREATE TABLE IF NOT EXISTS events(
               seq INTEGER PRIMARY KEY AUTOINCREMENT, task_id TEXT NOT NULL,
               event TEXT NOT NULL, detail TEXT NOT NULL, created REAL NOT NULL);
            """)
    @contextmanager
    def connect(self):
        c=sqlite3.connect(self.path,timeout=8,isolation_level=None)
        c.row_factory=sqlite3.Row
        try: yield c
        finally: c.close()
    @contextmanager
    def tx(self):
        with self.connect() as c:
            c.execute("BEGIN IMMEDIATE")
            try:
                yield c
                c.commit()
            except BaseException:
                c.rollback()
                raise
    def audit(self,c,tid,event,detail=None):
        c.execute("INSERT INTO events(task_id,event,detail,created) VALUES(?,?,?,?)",
                  (tid,event,canonical(detail or {}),time.time()))
    def _row(self,c,tid):
        row=c.execute("SELECT * FROM tasks WHERE id=?",(tid,)).fetchone()
        if row is None: raise Invalid("Unknown task")
        return row
    @staticmethod
    def _public(row, include_token=False):
        d=dict(row)
        for name in ("plan","result"):
            if d[name] is not None: d[name]=json.loads(d[name])
        if not include_token: d.pop("lease_token",None)
        d.pop("fingerprint",None)
        return d
    def _transition(self,c,tid,status,event,detail=None,**fields):
        # field names are internal literals only
        fields.update(status=status,updated=time.time())
        c.execute("UPDATE tasks SET "+",".join(k+"=?" for k in fields)+",revision=revision+1 WHERE id=?",
                  (*fields.values(),tid))
        self.audit(c,tid,event,detail)
        return self._public(self._row(c,tid))
    def _expire(self,c):
        now=time.time()
        for r in c.execute("SELECT id,status FROM tasks WHERE status IN ('claimed','cancel_requested') AND lease_until<=?",(now,)).fetchall():
            self._transition(c,r["id"],"interrupted","lease_expired",{"previous":r["status"]},
                             lease_token=None,lease_until=None)
    def submit(self,command,request_id,context=None):
        if not isinstance(command,str) or not command.strip() or len(command)>10000: raise Invalid("Invalid command")
        if not isinstance(request_id,str) or not re.fullmatch(r"[A-Za-z0-9._:-]{8,128}",request_id): raise Invalid("Invalid request ID")
        if context is not None and not isinstance(context,dict): raise Invalid("Invalid context")
        check_payload({"command":command,"context":context})
        p=plan(command,context)
        status={"proposed":"queued","awaiting_approval":"awaiting_approval",
            "blocked":"blocked","needs_context":"needs_context","cancel_requested":"needs_context"}[p["status"]]
        if p["status"]=="cancel_requested":
            p["question"]="Hangi görev iptal edilecek? Görev kimliği ile cancel çağrısı yap."
        fingerprint=hashlib.sha256(canonical([command,context or {}]).encode()).hexdigest()
        with self.tx() as c:
            old=c.execute("SELECT * FROM tasks WHERE request_id=?",(request_id,)).fetchone()
            if old:
                if old["fingerprint"]!=fingerprint: raise Conflict("Request ID reused for different data")
                return self._public(old)
            tid=str(uuid.uuid4()); now=time.time()
            c.execute("INSERT INTO tasks(id,request_id,fingerprint,command,plan,status,created,updated) VALUES(?,?,?,?,?,?,?,?)",
                      (tid,request_id,fingerprint,command,canonical(p),status,now,now))
            self.audit(c,tid,"submitted",{"status":status,"agent":p["agent"]})
            return self._public(self._row(c,tid))
    def get(self,tid):
        with self.tx() as c:
            self._expire(c)
            return self._public(self._row(c,tid))
    def list(self,limit=100):
        if not isinstance(limit,int) or not 1<=limit<=200: raise Invalid("Invalid limit")
        with self.tx() as c:
            self._expire(c)
            return [self._public(r) for r in c.execute("SELECT * FROM tasks ORDER BY created DESC LIMIT ?",(limit,))]
    def approve(self,tid,revision,approval_id):
        if not isinstance(approval_id,str) or not re.fullmatch(r"[A-Za-z0-9._:-]{8,128}",approval_id): raise Invalid("Invalid approval ID")
        with self.tx() as c:
            r=self._row(c,tid)
            if type(revision) is not int or r["revision"]!=revision or r["status"]!="awaiting_approval": raise Conflict("Stale or ineligible approval")
            # Record approval but do not grant external execution; this version has no external executor.
            return self._transition(c,tid,"blocked","approval_recorded",
                {"approval_id":approval_id,"reason":"External execution unsupported; approval is not authorization"},approval_id=approval_id)
    def claim(self,worker,lease_seconds=60):
        if not isinstance(worker,str) or not re.fullmatch(r"[A-Za-z0-9._:-]{1,80}",worker): raise Invalid("Invalid worker")
        if type(lease_seconds) is not int or not 1<=lease_seconds<=600: raise Invalid("Invalid lease")
        with self.tx() as c:
            self._expire(c)
            r=c.execute("SELECT * FROM tasks WHERE status='queued' ORDER BY created,id LIMIT 1").fetchone()
            if not r: return None
            token=secrets.token_urlsafe(32)
            self._transition(c,r["id"],"claimed","claimed",{"worker":worker},
                             worker=worker,lease_token=token,lease_until=time.time()+lease_seconds)
            return self._public(self._row(c,r["id"]),include_token=True)
    def cancel(self,tid,revision):
        with self.tx() as c:
            self._expire(c)
            r=self._row(c,tid)
            if type(revision) is not int or r["revision"]!=revision: raise Conflict("Stale revision")
            if r["status"] in TERMINAL or r["status"]=="cancel_requested": return self._public(r)
            if r["status"]=="claimed":
                return self._transition(c,tid,"cancel_requested","cancel_requested")
            return self._transition(c,tid,"cancelled","cancelled",lease_token=None,lease_until=None)
    def finish(self,tid,token,kind,result):
        if kind not in ("preview_ready","draft_ready","failed"): raise Invalid("Invalid result kind")
        check_payload(result)
        with self.tx() as c:
            self._expire(c)
            r=self._row(c,tid)
            if r["status"] not in ("claimed","cancel_requested") or not isinstance(token,str) or not secrets.compare_digest(r["lease_token"] or "",token):
                raise Conflict("Invalid, expired or superseded claim")
            if r["status"]=="cancel_requested":
                kind,result="cancelled",{"message":"Cancelled; worker result discarded"}
            return self._transition(c,tid,kind,"finished",{"kind":kind},result=canonical(result),lease_token=None,lease_until=None)
    def retry(self,tid,revision):
        with self.tx() as c:
            self._expire(c)
            r=self._row(c,tid)
            if type(revision) is not int or r["revision"]!=revision or r["status"] not in ("failed","interrupted"): raise Conflict("Retry requires failed/interrupted current revision")
            if json.loads(r["plan"])["requires_approval"]: raise Conflict("Cannot retry a restricted operation")
            return self._transition(c,tid,"queued","retry",worker=None,lease_token=None,lease_until=None,result=None)
    def events(self,tid):
        with self.connect() as c:
            self._row(c,tid)
            return [{**dict(r),"detail":json.loads(r["detail"])} for r in c.execute("SELECT * FROM events WHERE task_id=? ORDER BY seq",(tid,))]
