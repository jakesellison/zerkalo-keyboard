import { readFileSync, writeFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
const pages = Object.fromEntries(
  ['index', 'privacy', 'support'].map((name) => [
    name === 'index' ? '/' : '/' + name,
    gzipSync(readFileSync(new URL('./' + name + '.html', import.meta.url)), { level: 9 }).toString('base64'),
  ]),
);
writeFileSync(
  new URL('./worker.js', import.meta.url),
  `
const pages=new Map(Object.entries(${JSON.stringify(pages)}));
export default {
  async fetch(request) {
    const {pathname,searchParams}=new URL(request.url);
    const path=pathname.length>1 && pathname.endsWith('/') ? pathname.slice(0,-1) : pathname;
    if (path==='/downloads/Zerkalo-0.26.0-arm64.zip' && ['GET','HEAD'].includes(request.method)) {
      return Response.redirect(new URL('/downloads/Zerkalo-0.26.0-arm64-notarized.zip',request.url),302);
    }
    if (!pages.has(path) || (path!=='/' && searchParams.get('product')==='voice') ||
        !['GET','HEAD'].includes(request.method)) return fetch(request);
    const page=Uint8Array.from(atob(pages.get(path)), c=>c.charCodeAt(0));
    const body=request.method==='HEAD'?null:new Blob([page]).stream().pipeThrough(new DecompressionStream('gzip'));
    return new Response(body, {headers:{
      'Content-Type':'text/html; charset=utf-8',
      'Cache-Control':'public, max-age=60',
      'X-Content-Type-Options':'nosniff',
      'Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
      'Referrer-Policy':'strict-origin-when-cross-origin'
    }});
  }
}
`,
);
