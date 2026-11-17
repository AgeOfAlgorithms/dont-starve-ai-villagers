"""Dev only: a scripted "language model" for the AI Villagers' in-game test (an OpenAI-style chat completions server
Koetama asks: proxcomms' tools/devtest/run.sh with FAKE_LLM=1 FAKE_LLM_PY=<this file>). It plays a sensible villager
from the state text alone - so the run checks the whole loop (the question, the state, the call, the task, the next
question) without a real model:
  danger            -> attack "it" (or flee when its health is under 35%)
  in the dark       -> go_to fire
  starving / hungry -> eat (when the pack has food), else gather berries
  no axe            -> craft axe when it can, else gather twigs / flint
  an axe, few logs  -> chop
  logs, no fire     -> craft campfire when it can, else gather grass
  else              -> set_goals once, then gather grass
A player's line with "follow" -> follow them; a tool result -> no words. Every request is printed (one JSON a line).

    python tools/devtest/fake_llm.py <port>
"""
import http.server
import json
import re
import sys

GOALS = set()
ASKED = set()


def call(name, **args):
    return {'content': '', 'tool_calls': [{'id': 'call_' + name, 'type': 'function',
                                           'function': {'name': name, 'arguments': json.dumps(args)}}]}


def count(text, item):
    m = re.search(r'Pack: [^.]*?\b%s(?: x(\d+))?' % re.escape(item), text, re.I)
    return int(m.group(1) or 1) if m else 0


def decide(text, who):
    low = text.lower()
    # (one of the others is attacked: help)
    m = re.search(r'(\w+) is being attacked by ([\w ]+?),', text)
    if m:
        return call('attack', target=m.group(2))
    # (it walked over to talk: the line it came to say)
    m = re.search(r'You are with (\w+) now\. Say what you came to say \(([^)]*)\)', text)
    if m:
        return {'content': '%s, could you give me a %s, please?' % (m.group(1), m.group(2))}
    if 'Charlie' in text and 'IN THE DARK' in text:
        return call('go_to', place='fire')
    if '[danger' in low or 'in danger - think' in low:
        hp = re.search(r'You: health (\d+)%', text)
        if hp and int(hp.group(1)) < 35:
            return call('flee')
        return call('attack', target='it')
    can0 = re.search(r'You can craft now: ([^.]*)\.', text)
    night = re.search(r'Day \d+, (dusk|night)', text) is not None or 'Dusk has come' in text
    fire = re.search(r'fire (burning|low)', text) is not None
    if ('IN THE DARK' in text or night) and not fire:
        if can0 and 'campfire' in can0.group(1):
            return call('craft', item='campfire')
        if 'IN THE DARK' in text or 'Nearest light' in text:
            return call('go_to', place='fire')
    if 'IN THE DARK' in text:
        return call('go_to', place='fire')
    if night and fire:
        if 'fire low' in text and count(text, 'Log'):
            return call('fuel_fire')
        if 'You are resting' not in text:
            return call('rest')
        return {'content': ''}
    can = re.search(r'You can craft now: ([^.]*)\.', text)
    can = can.group(1) if can else ''
    hungry = 'starving' in low or 'hungry' in low
    if hungry and count(text, 'Berries'):
        return call('eat', food='')
    if hungry and re.search(r'Berry Bush[^;.]*\(to pick\)', text):
        return call('gather', what='berries', amount=4)
    has_axe = re.search(r'\bAxe\b', text.split('Around you')[0]) is not None
    if not has_axe:
        if re.search(r'\baxe\b', can):
            return call('craft', item='axe')
        if not count(text, 'Twigs'):
            return call('gather', what='twigs', amount=2)
        # (no flint lying about, another villager about: ask them for one - once)
        other = re.search(r'People: (?:[^.]*?; )?(Willow|Woodie|Wilson|Wendy|Wolfgang)\b', text)
        if not count(text, 'Flint') and 'Flint' not in text.split('Around you')[-1] and other and who not in ASKED:
            ASKED.add(who)
            return call('talk_to', who=other.group(1), about='flint')
        if not count(text, 'Flint'):
            return call('gather', what='flint', amount=1)
    if has_axe and count(text, 'Log') < 3:
        return call('chop', trees=1)
    if 'No camp yet' in text or 'NO FIRE PLACE' in text:
        if 'campfire' in can:
            return call('craft', item='campfire')
        return call('gather', what='grass', amount=3)
    if who not in GOALS:
        GOALS.add(who)
        return call('set_goals', goals=['keep the fire fed', 'gather food for the night'])
    if 'fire low' in text and count(text, 'Log'):
        return call('fuel_fire')
    return call('gather', what='grass', amount=3)


class Fake(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get('Content-Length', 0))) or b'{}')
        msgs = body.get('messages', [])
        last = msgs[-1] if msgs else {}
        text = str(last.get('content', ''))
        system = ' '.join(str(x.get('content', '')) for x in msgs if x.get('role') == 'system')
        who = (re.search(r'You are ([A-Z][\w\-. ]*?)[,:]', system) or re.search(r'()', '')).group(1) or '?'
        q = re.search(r'every name once: ([a-z0-9_=. ]+)\]', text)
        if q:
            said = text.split('[Koetama asks this')[0]
            names = [x.split('=')[0] for x in q.group(1).split()]
            mine = who.split()[0].lower() in said.lower()
            out = {'content': ' '.join('%s=%s' % (n, (0.95 if mine else 0.1) if n == 'topic' else 0.1) for n in names)}
        elif last.get('role') == 'tool':
            here = re.search(r'ok: (\w+) is right here', text)
            out = {'content': ('%s, could you give me a flint, please?' % here.group(1)) if here else ''}
        elif re.search(r'^(\w+): [^\n]*give me an? (\w+)', text, re.I | re.M):
            # (another villager asks for something by name: handed over, with a word)
            m = re.search(r'^(\w+): [^\n]*give me an? (\w+)', text, re.I | re.M)
            out = call('give', to=m.group(1), item=m.group(2), amount=1)
            out['content'] = '%s, here. Mind the edge.' % m.group(1)
        elif re.search(r'^[^\[\n]*: [^\n]*follow', text, re.I | re.M):
            m = re.search(r'^([^\[\n:]+): [^\n]*follow', text, re.I | re.M)
            out = call('follow', who=m.group(1).strip())
            out['content'] = 'Right behind you.'
        elif '[' in text:
            # (the state may come in the same message or in a system message: look at everything said last)
            ctx = text + ' ' + ' '.join(str(x.get('content', '')) for x in msgs[-3:] if x.get('role') != 'assistant')
            out = decide(ctx if 'You: health' in ctx else ctx + ' ' + system, who)
        else:
            out = {'content': 'Hm.'}
        print(json.dumps({'who': who, 'last': last, 'out': out}), flush=True)
        if body.get('stream'):
            chunks = []
            if out.get('content'):
                chunks.append({'choices': [{'index': 0, 'delta': {'role': 'assistant', 'content': out['content']}}]})
            for i, tc in enumerate(out.get('tool_calls', [])):
                chunks.append({'choices': [{'index': 0, 'delta': {'tool_calls': [dict(tc, index=i)]}}]})
            chunks.append({'choices': [{'index': 0, 'delta': {},
                                        'finish_reason': 'tool_calls' if out.get('tool_calls') else 'stop'}]})
            chunks.append({'choices': [], 'usage': {'prompt_tokens': 120, 'completion_tokens': 12}})
            data = ''.join('data: %s\n\n' % json.dumps(c) for c in chunks).encode() + b'data: [DONE]\n\n'
            self.send_response(200)
            self.send_header('Content-Type', 'text/event-stream')
        else:
            data = json.dumps({'choices': [{'message': out, 'finish_reason': 'stop'}],
                               'usage': {'prompt_tokens': 120, 'completion_tokens': 12}}).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *a):
        pass


if __name__ == '__main__':
    http.server.ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), Fake).serve_forever()
