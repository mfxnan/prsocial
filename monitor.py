#!/usr/bin/env python3
"""Dashboard web monitor prsocial.

    python monitor.py                 # http://127.0.0.1:8765
    cloudflared tunnel --url http://127.0.0.1:8765
Env: MONITOR_LOG, MONITOR_TOKEN, MONITOR_PORT.
"""
import html
import json
import os
import re
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlparse, parse_qs

LOG_FILE = os.environ.get("MONITOR_LOG", "pr_social_debug.log")
TOKEN = os.environ.get("MONITOR_TOKEN", "")
PORT = int(os.environ.get("MONITOR_PORT", "8765"))

PAGE = """<!doctype html><html lang=id><meta charset=utf-8>
<meta name=viewport content="width=device-width,initial-scale=1">
<title>MISI·KU monitor</title>
<style>
body{background:#0d1117;color:#e6edf3;font-family:system-ui;margin:0;padding:16px}
h1{font-size:20px}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:10px}
.card{background:#161b22;border:1px solid #30363d;border-radius:12px;padding:14px}
.num{font-size:28px;font-weight:700}.lbl{color:#8b949e;font-size:13px}
pre{background:#010409;border:1px solid #30363d;border-radius:12px;padding:12px;
overflow:auto;max-height:55vh;font-size:12px;white-space:pre-wrap}
.ok{color:#3fb950}.warn{color:#d29922}.bad{color:#f85149}
</style>
<h1>📊 MISI·KU monitor <span id=live class=ok>●</span></h1>
<div class=grid id=cards></div>
<h3>Log terakhir <button id=copy style="float:right;padding:6px 14px;border-radius:8px;border:0;background:#f59e0b;color:#111;font-weight:bold">📋 Copy log</button></h3><pre id=log>memuat…</pre>
<script>
const tok=new URLSearchParams(location.search).get('token')||'';
async function tick(){
 try{
  const r=await fetch('/api?token='+encodeURIComponent(tok));
  const d=await r.json();
  const items=[['Selesai',d.done,'ok'],['Feedback',d.feedback,d.feedback?'bad':''],
   ['Gagal',d.failed,d.failed?'warn':''],['Skip',d.skipped,''],
   ['Proxy',d.proxy,''],['Status',d.status,'warn'],['Update',d.updated,'']];
  document.getElementById('cards').innerHTML=items.map(
   x=>`<div class=card><div class="num ${x[2]}">${x[1]}</div><div class=lbl>${x[0]}</div></div>`).join('');
  const log=document.getElementById('log');log.textContent=d.log;
  log.scrollTop=log.scrollHeight;
  document.getElementById('live').textContent='● live';
 }catch(e){document.getElementById('live').textContent='● putus';}
}
tick();setInterval(tick,3000);
document.getElementById('copy').onclick=async()=>{
  const lines=document.getElementById('log').textContent.split('\\n');
  const text=lines.slice(-300).join('\\n').slice(-30000);
  try{await navigator.clipboard.writeText(text);
    document.getElementById('copy').textContent='✅ Tersalin '+Math.min(lines.length,300)+' baris';}
  catch(e){const ta=document.createElement('textarea');ta.value=text;
    document.body.appendChild(ta);ta.select();document.execCommand('copy');
    ta.remove();document.getElementById('copy').textContent='✅ Tersalin';}
  setTimeout(()=>document.getElementById('copy').textContent='📋 Copy log',2500);};
</script></html>"""


def tail(path, lines=300):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return "".join(f.readlines()[-lines:])
    except OSError:
        return "(log belum ada — program utama belum jalan?)"


def stats(text):
    done = len(re.findall(r"\[done\] #\d+ selesai", text))
    feedback = len(re.findall(r"\[feedback\]", text))
    failed = len(re.findall(r"\[fail\]", text))
    skipped = len(re.findall(r"places|skip", text, re.I))
    status = "jalan"
    if "istirahat" in text.splitlines()[-5:] and False:
        status = "istirahat"
    last = text.strip().splitlines()[-1] if text.strip() else ""
    if "cooldown" in last:
        status = "cooldown"
    elif "istirahat" in last:
        status = "istirahat"
    m = re.search(r"(\d{2}:\d{2}:\d{2})", last)
    # Status proxy dari log (sudah termasker, tanpa password).
    pools = re.findall(r"pool (\d+) proxy · istirahat (\d+)", text)
    if pools:
        total, resting = pools[-1]
        proxy = f"{int(total) - int(resting)}/{total} aktif"
    elif "tanpa proxy" in text:
        proxy = "langsung"
    else:
        singles = re.findall(r"proxy: ((?:https?|socks\w*)://[\w.\-]+:\d+)",
                             text)
        proxy = singles[-1] if singles else "-"
    return {"done": done, "feedback": feedback, "failed": failed,
            "skipped": skipped, "status": status, "proxy": proxy,
            "updated": m.group(1) if m else "-", "log": text}


class Handler(BaseHTTPRequestHandler):
    def _auth(self):
        q = parse_qs(urlparse(self.path).query)
        return not TOKEN or q.get("token", [""])[0] == TOKEN

    def do_GET(self):
        if not self._auth():
            self.send_response(403); self.end_headers()
            self.wfile.write(b"token salah"); return
        if urlparse(self.path).path == "/api":
            body = json.dumps(stats(tail(LOG_FILE))).encode()
            ctype = "application/json"
        else:
            body = PAGE.encode(); ctype = "text/html; charset=utf-8"
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.end_headers(); self.wfile.write(body)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    print(f"dashboard di http://127.0.0.1:{PORT}  log={LOG_FILE}")
    HTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
