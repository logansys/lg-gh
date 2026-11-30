import json, os, sys
from datetime import datetime, timezone, timedelta
from pathlib import Path

beijing = timezone(timedelta(hours=8))

def extract_data_context(jsonl_path, archive_root):
    sid = os.path.splitext(os.path.basename(jsonl_path))[0]
    with open(jsonl_path, 'r', encoding='utf-8', errors='replace') as f:
        raw = f.read()
    events = []
    for line in raw.strip().split('\n'):
        line = line.strip()
        if not line: continue
        try: events.append(json.loads(line))
        except: continue
    if not events: return None, 'no_events'

    tcs, wss, dms, tcs2, ths = [], [], [], [], []
    meta = {'source': 'unknown', 'first_ts': None}

    def to_bj(s):
        try:
            u = datetime.fromisoformat(s.replace('Z','+00:00'))
            return u.astimezone(beijing)
        except: return None

    for ev in events:
        ts = ev.get('timestamp', '')
        pl = ev.get('payload', {}) or {}
        tp = ev.get('type', '')
        if tp == 'session_meta' and pl:
            s = pl.get('source', '')
            meta['source'] = s if isinstance(s, str) else 'wrapper'
        if meta['first_ts'] is None and ts: meta['first_ts'] = ts

        if tp == 'turndata-context':
            tc = {}
            for k in ['turn_id','cwd','model','comp_hash','personality','approval_policy','current_date','timezone']:
                if pl.get(k): tc[k] = pl[k]
            if pl.get('workspace_roots'): tc['workspace_roots'] = list(pl['workspace_roots'])
            for k in ['sandbox_policy','permission_profile','file_system_sandbox_policy']:
                if pl.get(k): tc[k] = pl[k]
            bj = to_bj(ts)
            if bj: tc['event_time'] = bj.strftime('%Y-%m-%d %H:%M')
            tcs.append(tc)

        if tp == 'world_state':
            ws = {'full': pl.get('full', False)}
            state = pl.get('state', {}) or {}
            if state.get('agents_md'): ws['has_agents_md'] = True; ws['agents_md_len'] = len(state['agents_md'].get('text',''))
            if state.get('environments'): ws['has_environments'] = True
            bj = to_bj(ts)
            if bj: ws['event_time'] = bj.strftime('%Y-%m-%d %H:%M')
            wss.append(ws)

        if tp == 'response_item' and pl.get('role') == 'developer':
            dm = {}
            content = pl.get('content', []) or []
            dm['content_blocks'] = len(content)
            dm['total_len'] = sum(len(b.get('text','')) for b in content if b.get('type') == 'input_text')
            dm['summary'] = [(b.get('text','')[:200] if b.get('type')=='input_text' else '') for b in content]
            bj = to_bj(ts)
            if bj: dm['event_time'] = bj.strftime('%Y-%m-%d %H:%M')
            dms.append(dm)

        if tp == 'event_msg' and pl.get('type') == 'task_complete':
            evt = {'turn_id': pl.get('turn_id'), 'started_at': pl.get('started_at'),
                   'completed_at': pl.get('completed_at'), 'duration_ms': pl.get('duration_ms'),
                   'last_agent_message': 'null' if not pl.get('last_agent_message') else 'present'}
            if pl.get('error'): evt['error'] = pl['error']
            bj = to_bj(ts)
            if bj: evt['event_time'] = bj.strftime('%Y-%m-%d %H:%M')
            tcs2.append(evt)

        if tp == 'event_msg' and pl.get('type') == 'thread_settings_applied':
            th = {'settings': pl.get('thread_settings', {})}
            bj = to_bj(ts)
            if bj: th['event_time'] = bj.strftime('%Y-%m-%d %H:%M')
            ths.append(th)

    bj_date = None
    if meta['first_ts']:
        bj = to_bj(meta['first_ts'])
        if bj: bj_date = bj.strftime('%Y-%m-%d')
    if not bj_date: bj_date = datetime.now(beijing).strftime('%Y-%m-%d')

    ucnt = sum(1 for ev in events if ev.get('type')=='event_msg' and (ev.get('payload') or {}).get('type')=='user_message')
    acnt = sum(1 for ev in events if ev.get('type')=='response_item' and (ev.get('payload') or {}).get('role')=='assistant')

    def esc(s):
        return s.replace('[', '(').replace(']', ')')

    L = []
    L.append('---')
    L.append(f'title: "JSONL Context Data - {sid}"')
    L.append('type: jsonldata-context_archive')
    L.append(f'session_id: "{sid}"')
    L.append(f'archive_date: "{bj_date}"')
    L.append(f'source: "{meta["source"]}"')
    L.append(f'total_events: {len(events)}')
    L.append(f'turndata-context_count: {len(tcs)}')
    L.append(f'world_state_count: {len(wss)}')
    L.append(f'developer_message_count: {len(dms)}')
    L.append(f'task_complete_count: {len(tcs2)}')
    L.append(f'thread_settings_count: {len(ths)}')
    L.append(f'user_message_count: {ucnt}')
    L.append(f'assistant_message_count: {acnt}')
    L.append(f'is_main_thread: {"true" if ucnt>0 or acnt>0 else "false"}')
    L.append(f'generated: "{datetime.now(beijing).strftime("%Y-%m-%d %H:%M")}"')
    L.append('---')
    L.append('')
    L.append(f'# JSONL Context Data - {sid}')
    L.append('')
    L.append('> Companion to 会话存档 archive. Non-dialogue data layers extracted per A2057 MUST-C10.')
    L.append('')
    if tcs:
        L.append('## Turn Context')
        L.append('')
        for i,tc in enumerate(tcs):
            lbl = '(First Turn Full Snapshot)' if i==0 else f'(Turn {i+1})'
            L.append(f'### Turn {i+1} {lbl}')
            L.append('')
            for k in ['event_time','turn_id','cwd','model','comp_hash','personality','approval_policy','current_date','timezone']:
                if k in tc: L.append('- `' + k + '`: ' + str(tc[k]))
            if 'workspace_roots' in tc: L.append(f'- workspace_roots: {json.dumps(tc["workspace_roots"])}')
            for k in ['sandbox_policy','permission_profile','file_system_sandbox_policy']:
                if k in tc: L.append(f'- {k}: {json.dumps(tc[k], ensure_ascii=False)}')
            L.append('')

    if wss:
        L.append('## World State')
        L.append('')
        for i,ws in enumerate(wss):
            fs = 'full' if ws.get('full') else 'incremental'
            L.append(f'### World State {i+1} ({fs})')
            L.append('')
            if ws.get('event_time'): L.append(f'- event_time: {ws["event_time"]}')
            if ws.get('has_agents_md'): L.append(f'- has_agents_md: true ({ws.get("agents_md_len",0)} chars)')
            if ws.get('has_environments'): L.append('- has_environments: true')
            L.append('')

    if dms:
        L.append('## Developer Messages')
        L.append('')
        for i,dm in enumerate(dms):
            L.append(f'### Developer Block {i+1}')
            L.append('')
            if dm.get('event_time'): L.append(f'- event_time: {dm["event_time"]}')
            L.append(f'- content_blocks: {dm["content_blocks"]}')
            L.append(f'- total_text_length: {dm["total_len"]} chars')
            L.append('')
            for j,summary in enumerate(dm.get('summary',[])):
                L.append(f'  Block {j+1}: {summary}')
                L.append('')

    if tcs2:
        L.append('## Task Complete Events')
        L.append('')
        L.append('| # | event_time | turn_id | duration_ms | last_agent | error |')
        L.append('|---|---|---|---|---|---|')
        for i,tc in enumerate(tcs2):
            err = tc.get('error',{}).get('message','')[:100] if 'error' in tc else '-'
            L.append(f'| {i+1} | {tc.get("event_time","")} | {tc.get("turn_id","")} | {tc.get("duration_ms","")} | {tc.get("last_agent_message","")} | {err} |')
        L.append('')

    if ths:
        L.append('## Thread Settings')
        L.append('')
        for i,th in enumerate(ths):
            L.append(f'### Change {i+1}')
            L.append('')
            if th.get('event_time'): L.append(f'- event_time: {th["event_time"]}')
            L.append('')
            L.append('```json')
            L.append(json.dumps(th['settings'], ensure_ascii=False, indent=2))
            L.append('```')
            L.append('')

    L.append('## Summary')
    L.append('')
    L.append('| Metric | Value |')
    L.append('|---|---|')
    L.append(f'| Total Events | {len(events)} |')
    L.append(f'| Turn Context | {len(tcs)} |')
    L.append(f'| World State | {len(wss)} |')
    L.append(f'| Developer Messages | {len(dms)} |')
    L.append(f'| Task Complete | {len(tcs2)} |')
    L.append(f'| Thread Settings | {len(ths)} |')
    L.append(f'| User Messages | {ucnt} |')
    L.append(f'| Assistant Messages | {acnt} |')

    return '\n'.join(L), bj_date

if __name__ == '__main__':
    if len(sys.argv) < 3:
        print('Usage: python extract-jsonl-context-companion.py <jsonl_path> <external_archive_root>')
        sys.exit(1)
    jp = sys.argv[1]
    qr = sys.argv[2]
    if 'H-会话层' in Path(qr).parts:
        print('H-会话层 is retired; external_archive_root must point outside Logan')
        sys.exit(2)
    result, bj_date = extract_data_context(jp, qr)
    if result:
        sid = os.path.splitext(os.path.basename(jp))[0]
        ctx_dir = os.path.join(qr, bj_date, 'data-context')
        os.makedirs(ctx_dir, exist_ok=True)
        fname = sid + '-context.md'
        out_path = os.path.join(ctx_dir, fname)
        with open(out_path, 'w', encoding='utf-8-sig') as f:
            f.write(result)
        print(f'OK: {out_path} ({len(result)} bytes)')
    else:
        print(f'SKIP (no events): {jp}')
