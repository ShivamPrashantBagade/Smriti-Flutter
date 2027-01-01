#!/usr/bin/env python3
"""Writes a saved state for the smoke tests: smoke_state.py <out.json> [theme-in-progress | alarm:<minutes> | off:<minutes>]"""
import json, sys, time
now = time.localtime(); ms = int(time.time() * 1000); out, what = sys.argv[1], (sys.argv[2:] or [''])[0]
day = time.strftime('%Y-%m-%d')
def drill(i, name, minute, dur, theme, music='infinite_love'):
    minute %= 1440
    return {'id': i, 'name': name, 'hour': minute // 60, 'minute': minute % 60, 'dur': dur, 'cat': 'SWAROOP', 'msg': '', 'theme': theme, 'days': 127, 'on': True,
            'music': music, 'sched': True, 'fs': True, 'src': '', 'line': 'A moment for remembrance', 'tod': ''}
m = now.tm_hour * 60 + now.tm_min
drills = [drill('a', 'Panch Swarup Drill', m - 90, 5, 'panch'), drill('b', 'Soul Consciousness Drill', m + 200, 3, 'supremesoul'), drill('c', 'Sakash Drill', m + 300, 4, 'sakash')]
s = {'v': 11, 'drills': drills, 'prefs': {'onboarded': True, 'mode': 'HOME', 'appearance': 'DARK', 'langChosen': True}, 'completions': [{'id': 'a', 'date': day, 'sec': 300, 'at': ms - 600000, 'full': True}],
     'journeyStart': day, 'bells': {'enabled': True, 'quiet': False, 'interval': 60}}
if what.startswith('alarm:'):
    drills.append(drill('alarm', 'Alarm Test Drill', m + int(what[6:]), 3, 'paramdham'))
elif what.startswith('off:'):
    s['masterOff'] = {'start': (ms // 60000 + int(what[4:])) * 60000, 'end': 0, 'reason': 'madhuban', 'handled': ms}
elif what:
    drills.append(drill('t', what + ' drill', m + 100, 5, what))
    s['active'] = {'id': 't', 'start': ms - 4000, 'pausedTotal': 0, 'pausedAt': 0, 'office': False}
json.dump(s, open(out, 'w'))
