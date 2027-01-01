// locus.nitorel.com: static landing, legal/trust pages, and SEO/GEO/AEO discovery files
// bundled into the Cloudflare Worker as modules.
import html from '../public/index.html'
import gizlilikHtml from '../public/gizlilik.html'
import kullanimHtml from '../public/kullanim-sartlari.html'
import cerezHtml from '../public/cerez-politikasi.html'
import guvenlikHtml from '../public/guvenlik.html'
import lisansHtml from '../public/lisans.html'
import notFoundHtml from '../public/404.html'
import logoPng from '../public/img/nitorel-locus.png'
import locusSynapse from '../public/img/locus-synapse-preview.webp'
import favicon from '../public/favicon.ico'
import appleTouchIcon from '../public/apple-touch-icon.png'
import ogImage from '../public/og-image.png'
import frauncesLatin from '../public/fonts/fraunces-latin-opsz-normal.woff2'
import frauncesExt from '../public/fonts/fraunces-latin-ext-opsz-normal.woff2'
import interLatin from '../public/fonts/inter-latin-wght-normal.woff2'
import interExt from '../public/fonts/inter-latin-ext-wght-normal.woff2'
import mono from '../public/fonts/jetbrains-mono-latin-wght-normal.woff2'
import outfitLatin from '../public/fonts/outfit-latin-wght-normal.woff2'
import outfitExt from '../public/fonts/outfit-latin-ext-wght-normal.woff2'
import footerCss from '../public/nitorel-footer.css'
import subpageCss from '../public/subpage.css'
import robotsTxt from '../public/robots.txt'
import sitemapXml from '../public/sitemap.xml'
import llmsTxt from '../public/llms.txt'
import llmsFullTxt from '../public/llms-full.txt'
import securityTxt from '../public/security.txt'
import releaseKey from '../public/nitorel-release.asc'
import manifestJson from '../public/manifest.webmanifest'
import versionJson from '../public/version.json'
import synapseLoop from '../public/media/synapse.mp4'
import synapseStill from '../public/media/synapse.webp'
import synapseThumb from '../public/media/synapse-thumb.webp'
import archiveLoop from '../public/media/archive.mp4'
import archiveStill from '../public/media/archive.webp'
import archiveThumb from '../public/media/archive-thumb.webp'
import genesisLoop from '../public/media/genesis.mp4'
import genesisStill from '../public/media/genesis.webp'
import genesisThumb from '../public/media/genesis-thumb.webp'
import confluenceLoop from '../public/media/confluence.mp4'
import confluenceStill from '../public/media/confluence.webp'
import confluenceThumb from '../public/media/confluence-thumb.webp'
import deepFocusLoop from '../public/media/deep-focus.mp4'
import deepFocusStill from '../public/media/deep-focus.webp'
import deepFocusThumb from '../public/media/deep-focus-thumb.webp'

const LONG = 'public, max-age=31536000, immutable'
const WEEK = 'public, max-age=604800'
const HOUR = 'public, max-age=3600'
const PAGE = 'public, max-age=300'

const HTML_TYPE = 'text/html; charset=utf-8'
const TEXT_TYPE = 'text/plain; charset=utf-8'

const files = {
  '/': [html, HTML_TYPE, PAGE],
  '/gizlilik': [gizlilikHtml, HTML_TYPE, PAGE],
  '/kullanim-sartlari': [kullanimHtml, HTML_TYPE, PAGE],
  '/cerez-politikasi': [cerezHtml, HTML_TYPE, PAGE],
  '/guvenlik': [guvenlikHtml, HTML_TYPE, PAGE],
  '/lisans': [lisansHtml, HTML_TYPE, PAGE],
  '/favicon.ico': [favicon, 'image/x-icon', HOUR],
  '/apple-touch-icon.png': [appleTouchIcon, 'image/png', WEEK],
  '/og-image.png': [ogImage, 'image/png', WEEK],
  '/manifest.webmanifest': [manifestJson, 'application/manifest+json; charset=utf-8', HOUR],
  '/img/nitorel-locus.png': [logoPng, 'image/png', WEEK],
  '/img/locus-synapse-preview.webp': [locusSynapse, 'image/webp', WEEK],
  '/fonts/fraunces-latin-opsz-normal.woff2': [frauncesLatin, 'font/woff2', LONG],
  '/fonts/fraunces-latin-ext-opsz-normal.woff2': [frauncesExt, 'font/woff2', LONG],
  '/fonts/inter-latin-wght-normal.woff2': [interLatin, 'font/woff2', LONG],
  '/fonts/inter-latin-ext-wght-normal.woff2': [interExt, 'font/woff2', LONG],
  '/fonts/jetbrains-mono-latin-wght-normal.woff2': [mono, 'font/woff2', LONG],
  '/fonts/outfit-latin-wght-normal.woff2': [outfitLatin, 'font/woff2', LONG],
  '/fonts/outfit-latin-ext-wght-normal.woff2': [outfitExt, 'font/woff2', LONG],
  '/media/synapse.mp4': [synapseLoop, 'video/mp4', WEEK],
  '/media/synapse.webp': [synapseStill, 'image/webp', WEEK],
  '/media/synapse-thumb.webp': [synapseThumb, 'image/webp', WEEK],
  '/media/archive.mp4': [archiveLoop, 'video/mp4', WEEK],
  '/media/archive.webp': [archiveStill, 'image/webp', WEEK],
  '/media/archive-thumb.webp': [archiveThumb, 'image/webp', WEEK],
  '/media/genesis.mp4': [genesisLoop, 'video/mp4', WEEK],
  '/media/genesis.webp': [genesisStill, 'image/webp', WEEK],
  '/media/genesis-thumb.webp': [genesisThumb, 'image/webp', WEEK],
  '/media/confluence.mp4': [confluenceLoop, 'video/mp4', WEEK],
  '/media/confluence.webp': [confluenceStill, 'image/webp', WEEK],
  '/media/confluence-thumb.webp': [confluenceThumb, 'image/webp', WEEK],
  '/media/deep-focus.mp4': [deepFocusLoop, 'video/mp4', WEEK],
  '/media/deep-focus.webp': [deepFocusStill, 'image/webp', WEEK],
  '/media/deep-focus-thumb.webp': [deepFocusThumb, 'image/webp', WEEK],
  '/nitorel-footer.css': [footerCss, 'text/css; charset=utf-8', HOUR],
  '/subpage.css': [subpageCss, 'text/css; charset=utf-8', HOUR],
  '/robots.txt': [robotsTxt, TEXT_TYPE, HOUR],
  '/sitemap.xml': [sitemapXml, 'application/xml; charset=utf-8', HOUR],
  '/llms.txt': [llmsTxt, TEXT_TYPE, HOUR],
  '/llms-full.txt': [llmsFullTxt, TEXT_TYPE, HOUR],
  '/.well-known/security.txt': [securityTxt, TEXT_TYPE, HOUR],
  '/security.txt': [securityTxt, TEXT_TYPE, HOUR],
  '/nitorel-release.asc': [releaseKey, TEXT_TYPE, HOUR],
  '/version.json': [versionJson, 'application/json; charset=utf-8', PAGE]
}

const redirects = {
  '/index.html': '/',
  '/gizlilik.html': '/gizlilik',
  '/kullanim-sartlari.html': '/kullanim-sartlari',
  '/kullanim-kosullari': '/kullanim-sartlari',
  '/kullanim-kosullari.html': '/kullanim-sartlari',
  '/cerez-politikasi.html': '/cerez-politikasi',
  '/guvenlik.html': '/guvenlik',
  '/lisans.html': '/lisans',
  '/privacy': '/gizlilik',
  '/terms': '/kullanim-sartlari',
  '/cookies': '/cerez-politikasi',
  '/security': '/guvenlik',
  '/license': '/lisans'
}

const HTML_CSP = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data:",
  "font-src 'self'",
  "connect-src 'self'",
  "base-uri 'self'",
  "form-action 'self'",
  "object-src 'none'",
  "frame-ancestors 'none'",
  'upgrade-insecure-requests'
].join('; ')

const PERMISSIONS_POLICY =
  'camera=(), microphone=(), geolocation=(), interest-cohort=(), browsing-topics=()'

function baseHeaders(url, type, cache) {
  const headers = {
    'content-type': type,
    'cache-control': cache,
    'x-content-type-options': 'nosniff',
    'x-frame-options': 'DENY',
    'referrer-policy': 'strict-origin-when-cross-origin',
    'permissions-policy': PERMISSIONS_POLICY
  }
  if (type === HTML_TYPE) {
    headers['content-security-policy'] = HTML_CSP
  }
  if (url.protocol === 'https:') {
    headers['strict-transport-security'] = 'max-age=31536000'
  }
  return headers
}

// Safari only plays video from servers that answer byte ranges.
function sendVideo(request, body, headers) {
  const size = body.byteLength
  const head = request.method === 'HEAD'
  headers['accept-ranges'] = 'bytes'
  const range = request.headers.get('range')?.match(/^bytes=(\d*)-(\d*)$/)
  if (!range || (!range[1] && !range[2])) return new Response(head ? null : body, { headers })
  const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]))
  const end = range[1] && range[2] ? Math.min(Number(range[2]), size - 1) : size - 1
  if (start > end) {
    return new Response(null, { status: 416, headers: { ...headers, 'content-range': `bytes */${size}` } })
  }
  headers['content-range'] = `bytes ${start}-${end}/${size}`
  return new Response(head ? null : body.slice(start, end + 1), { status: 206, headers })
}

function stripTrailingSlashes(pathname) {
  let end = pathname.length
  while (end > 1 && pathname.charCodeAt(end - 1) === 47) end -= 1
  return end === pathname.length ? pathname : pathname.slice(0, end)
}

export default {
  fetch(request) {
    const url = new URL(request.url)
    if (url.protocol === 'http:' && url.hostname !== 'localhost' && url.hostname !== '127.0.0.1') {
      url.protocol = 'https:'
      return new Response(null, {
        status: 308,
        headers: {
          location: url.toString(),
          'cache-control': 'no-store'
        }
      })
    }
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return new Response(null, { status: 405, headers: { allow: 'GET, HEAD' } })
    }

    const { pathname } = url

    if (pathname.length > 1 && pathname.endsWith('/')) {
      const clean = stripTrailingSlashes(pathname)
      const target = redirects[clean] ?? (files[clean] ? clean : null)
      if (target) {
        url.pathname = target
        return new Response(null, {
          status: 301,
          headers: {
            location: url.toString(),
            'cache-control': HOUR
          }
        })
      }
    }

    if (redirects[pathname]) {
      url.pathname = redirects[pathname]
      return new Response(null, {
        status: 301,
        headers: {
          location: url.toString(),
          'cache-control': HOUR
        }
      })
    }

    const hit = files[pathname]
    if (!hit) {
      const headers = {
        ...baseHeaders(url, HTML_TYPE, 'no-store'),
        'x-robots-tag': 'noindex, follow'
      }
      return new Response(request.method === 'HEAD' ? null : notFoundHtml, {
        status: 404,
        headers
      })
    }

    const [body, type, cache] = hit
    const headers = baseHeaders(url, type, cache)
    if (type === 'video/mp4') return sendVideo(request, body, headers)
    if (pathname === '/' || pathname === '/llms.txt' || pathname === '/llms-full.txt') {
      headers['x-robots-tag'] = 'index, follow'
    }
    return new Response(request.method === 'HEAD' ? null : body, { headers })
  }
}
