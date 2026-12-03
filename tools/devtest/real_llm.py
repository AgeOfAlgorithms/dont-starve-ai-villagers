"""Dev only: the REAL model for an in-game run (the user, 2026-11-16: "you can call deepseek directly"). A small
OpenAI-style server the test Koetama asks (proxcomms' run.sh: FAKE_LLM=1 FAKE_LLM_PY=<this file>); it sends each
request on to the model of the user's own Koetama settings (url, model; the key is Koetama's DPAPI-protected one,
decrypted in memory, never written or printed) with thinking off, and logs every exchange (what the model was asked
last, what it said and called, the tokens). A hard cap on tokens per run (CAP_IN / CAP_OUT): past it every request
gets a 429, which Koetama reports as an error and the villagers freeze.

    python tools/devtest/real_llm.py <port>
"""
import ctypes
import ctypes.wintypes as wt
import http.server
import json
import os
import sys
import threading
import urllib.request

CAP_IN = int(os.environ.get('LLM_CAP_IN', 700_000))
CAP_OUT = int(os.environ.get('LLM_CAP_OUT', 40_000))
USED = {'in': 0, 'out': 0, 'cached': 0, 'requests': 0}
LOCK = threading.Lock()
PATCHED = [0]


class _Blob(ctypes.Structure):
    _fields_ = [('cbData', wt.DWORD), ('pbData', ctypes.POINTER(ctypes.c_char))]


def _unprotect(data):
    src = _Blob(len(data), ctypes.cast(ctypes.create_string_buffer(data, len(data)), ctypes.POINTER(ctypes.c_char)))
    out = _Blob()
    if not ctypes.windll.crypt32.CryptUnprotectData(ctypes.byref(src), None, None, None, None, 0, ctypes.byref(out)):
        raise RuntimeError('CryptUnprotectData failed')
    try:
        return ctypes.string_at(out.pbData, out.cbData)
    finally:
        ctypes.windll.kernel32.LocalFree(out.pbData)


def settings():
    p = os.path.join(os.environ['LOCALAPPDATA'], 'Koetama', 'settings.json')
    llm = json.load(open(p, encoding='utf-8'))['llm']
    k = llm['key']
    if k.startswith('dpapi:'):
        key = _unprotect(bytes.fromhex(k[6:])).decode('utf-8')
    elif k.startswith('plain:'):
        key = bytes.fromhex(k[6:]).decode('utf-8')
    else:
        key = k
    return llm['url'].rstrip('/'), llm['model'], key


URL, MODEL, KEY = settings()


class Proxy(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get('Content-Length', 0))) or b'{}')
        stream = body.pop('stream', False)
        body.pop('stream_options', None)
        body['model'] = MODEL
        body['thinking'] = {'type': 'disabled'}
        # (a workaround, 2026-11-16: an agent's empty reply is kept by Koetama as an assistant message with no content,
        #  which the provider rejects with 400 for every later request of that agent - reported to the Koetama session)
        for mm in body.get('messages', []):
            if mm.get('role') == 'assistant' and not mm.get('content') and not mm.get('tool_calls'):
                mm['content'] = ''
                PATCHED[0] += 1
        with LOCK:
            over = USED['in'] >= CAP_IN or USED['out'] >= CAP_OUT
        if over:
            print(json.dumps({'cap': USED}), flush=True)
            self.send_response(429)
            self.send_header('Content-Length', '2')
            self.end_headers()
            self.wfile.write(b'{}')
            return
        req = urllib.request.Request(URL + '/chat/completions', data=json.dumps(body).encode('utf-8'),
                                     headers={'Content-Type': 'application/json', 'Authorization': 'Bearer ' + KEY})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                d = json.loads(r.read().decode('utf-8'))
        except Exception as e:  # noqa: BLE001
            detail = ''
            try:
                detail = e.read().decode('utf-8', 'replace')[:400]
            except Exception:  # noqa: BLE001
                pass
            print(json.dumps({'error': str(e)[:300], 'detail': detail,
                              'roles': [mm.get('role') for mm in body.get('messages', [])][-8:]}), flush=True)
            self.send_response(502)
            self.send_header('Content-Length', '2')
            self.end_headers()
            self.wfile.write(b'{}')
            return
        msg = d['choices'][0]['message']
        u = d.get('usage', {})
        with LOCK:
            USED['in'] += u.get('prompt_tokens', 0)
            USED['out'] += u.get('completion_tokens', 0)
            USED['cached'] += u.get('prompt_cache_hit_tokens', 0)
            USED['requests'] += 1
            used = dict(USED)
        msgs = body.get('messages', [])
        system = next((str(m.get('content', '')) for m in msgs if m.get('role') == 'system'), '')
        print(json.dumps({'system': system[:160], 'last': msgs[-1] if msgs else None, 'said': msg.get('content'),
                          'calls': [(c['function']['name'], c['function'].get('arguments')) for c in msg.get('tool_calls') or []],
                          'used': used, 'patched': PATCHED[0]}), flush=True)     # (ascii: the console is cp1252 - a dash killed the request)
        if stream:
            chunks = []
            if msg.get('content'):
                chunks.append({'choices': [{'index': 0, 'delta': {'role': 'assistant', 'content': msg['content']}}]})
            for i, tc in enumerate(msg.get('tool_calls') or []):
                chunks.append({'choices': [{'index': 0, 'delta': {'tool_calls': [dict(tc, index=i)]}}]})
            chunks.append({'choices': [{'index': 0, 'delta': {},
                                        'finish_reason': 'tool_calls' if msg.get('tool_calls') else 'stop'}]})
            chunks.append({'choices': [], 'usage': u})
            data = ''.join('data: %s\n\n' % json.dumps(c) for c in chunks).encode() + b'data: [DONE]\n\n'
            ctype = 'text/event-stream'
        else:
            data = json.dumps(d).encode()
            ctype = 'application/json'
        self.send_response(200)
        self.send_header('Content-Type', ctype)
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *a):
        pass


if __name__ == '__main__':
    print(json.dumps({'model': MODEL, 'cap_in': CAP_IN, 'cap_out': CAP_OUT}), flush=True)
    http.server.ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), Proxy).serve_forever()
