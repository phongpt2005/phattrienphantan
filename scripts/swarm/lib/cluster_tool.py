#!/usr/bin/env python3
"""Công cụ dùng chung cho cụm 3 máy, chạy TRONG mạng dms-net (image patroni có sẵn python3 và psycopg).

  status                     in máy chính, bản sao, độ trễ của mọi cụm CSDL (trung tâm và từng phòng)
  rebalance [--dry-run]      đưa máy chính của từng cụm CSDL về máy ưu tiên (switchover có kiểm soát, không mất dữ liệu)
  leader <scope>             in tên node đang là máy chính của một cụm (vd central, hr)
  writer --scope S --seconds N
                             ghi liên tục qua HAProxy của cụm, mỗi lần ghi in 'ack <id> <t>' hoặc 'err <id> <t>';
                             cuối cùng đối chiếu: RTO (giây gián đoạn ghi) và RPO (số dòng đã xác nhận bị mất)

Biến môi trường: DMS_SCOPES="central hr acc sales", PREFERRED="central=central-pg-1 hr=hr-pg-1 ...",
mật khẩu CSDL trong PG_<SCOPE>_USER / PG_<SCOPE>_PASSWORD / PG_<SCOPE>_DB (do script gọi truyền vào, không in ra).
"""
import json
import os
import sys
import time
import urllib.request

SCOPES = os.environ.get("DMS_SCOPES", "central hr acc sales").split()
# Máy ưu tiên đặt máy chính, theo phòng: trung tâm và HR ở máy 1, ACC ở máy 2, SALES ở máy 3.
# Mỗi phòng ghi trên một máy riêng; 2 bản sao của mỗi phòng vẫn ở 2 máy còn lại.
DEFAULT_PREF = "central=central-pg-1 hr=hr-pg-1 acc=acc-pg-2 sales=sales-pg-3"


def http(url, method="GET", body=None, timeout=3):
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Content-Type": "application/json"}
    # API quản trị của Patroni (switchover, reinitialize) đòi Basic auth: tài khoản patroni / INTERNAL_SERVICE_TOKEN
    pw = os.environ.get("PATRONI_API_PASSWORD")
    if method != "GET" and pw:
        import base64
        headers["Authorization"] = "Basic " + base64.b64encode(f"patroni:{pw}".encode()).decode()
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()
    except Exception as e:  # mạng, DNS, timeout
        return 0, str(e)


def cluster(scope):
    """Trạng thái cụm Patroni theo lời của node đầu tiên trả lời; None nếu không node nào trả lời."""
    for n in (1, 2, 3):
        code, body = http(f"http://{scope}-pg-{n}:8008/cluster")
        if code == 200:
            try:
                return json.loads(body)
            except ValueError:
                pass
    return None


def leader(scope):
    c = cluster(scope)
    if not c:
        return None
    for m in c.get("members", []):
        if m.get("role") == "leader":
            return m["name"]
    return None


def cmd_status():
    for s in SCOPES:
        c = cluster(s)
        if not c:
            print(f"{s:8} KHÔNG node nào trả lời")
            continue
        parts = []
        for m in sorted(c.get("members", []), key=lambda m: m["name"]):
            role = {"leader": "CHÍNH", "sync_standby": "sao-đồng-bộ", "quorum_standby": "sao-quorum",
                    "replica": "sao"}.get(m.get("role"), m.get("role"))
            lag = m.get("lag")
            lag_s = "" if lag in (None, 0, "") else f" trễ={lag}"
            parts.append(f"{m['name']}:{role}/{m.get('state')}{lag_s}")
        print(f"{s:8} " + "  ".join(parts))


def cmd_rebalance(dry):
    pref = dict(x.split("=", 1) for x in (os.environ.get("PREFERRED") or DEFAULT_PREF).split())
    rc = 0
    for s in SCOPES:
        want = pref.get(s)
        c = cluster(s)
        if not want or not c:
            print(f"{s:8} bỏ qua (không có máy ưu tiên hoặc cụm không trả lời)")
            continue
        cur = next((m["name"] for m in c["members"] if m.get("role") == "leader"), None)
        cand = next((m for m in c["members"] if m["name"] == want), None)
        if cur == want:
            print(f"{s:8} đã đúng: máy chính {cur}")
            continue
        if not cand or cand.get("state") not in ("streaming", "running"):
            print(f"{s:8} giữ {cur}: {want} chưa sẵn sàng ({cand.get('state') if cand else 'vắng mặt'})")
            continue
        if dry:
            print(f"{s:8} sẽ chuyển {cur} -> {want}")
            continue
        t0 = time.time()
        # Patroni chỉ cho chuyển tới bản sao đang trong nhóm xác nhận đồng bộ (bảo vệ dữ liệu). Bản sao vừa bắt kịp
        # có thể chưa được đưa vào nhóm: thử lại vài lần, mỗi lần cách 15 giây.
        ok, code, body = False, 0, ""
        for attempt in range(6):
            code, body = http(f"http://{cur}:8008/switchover", "POST", {"leader": cur, "candidate": want}, timeout=60)
            for _ in range(30):
                ok = leader(s) == want
                if ok or code != 200:
                    break
                time.sleep(1)
            if ok:
                break
            if code == 503 and ("sync_standbys" in body or "no healthy members" in body):
                print(f"{s:8} {want} chưa vào nhóm xác nhận đồng bộ, thử lại sau 15 giây (lần {attempt + 1}/6)")
                time.sleep(15)
                continue
            break
        print(f"{s:8} {'OK' if ok else 'LỖI'} chuyển {cur} -> {want} trong {time.time() - t0:.1f}s ({code} {body.strip()[:120]})")
        rc |= 0 if ok else 1
    return rc


def cmd_watch():
    """Chạy mãi (service failback của cụm). Mỗi 15 giây, với từng cụm CSDL:
    - Trả bản chính về máy ưu tiên (PREFERRED) khi bản sao ở máy đó đã streaming, trễ dưới 1 MB, liên tục >= STABLE_SECONDS.
      Dùng switchover có kiểm soát (không mất dữ liệu). Bật/tắt bằng FAILBACK=on/off.
    - Dựng lại bản sao (không phải máy chính) đứng ở stopped / start failed quá REINIT_AFTER giây (lỗi lệch dòng thời gian
      sau khi đổi máy chính mà pg_rewind không xử lý được). Bật/tắt bằng AUTO_REINIT=on/off.
    Không làm gì khi cụm không có máy chính (đang bầu) hoặc etcd không trả lời."""
    pref = dict(x.split("=", 1) for x in (os.environ.get("PREFERRED") or DEFAULT_PREF).split())
    stable = int(os.environ.get("STABLE_SECONDS", "60"))
    reinit_after = int(os.environ.get("REINIT_AFTER", "120"))
    failback = os.environ.get("FAILBACK", "on") == "on"
    auto_reinit = os.environ.get("AUTO_REINIT", "on") == "on"
    ok_since, bad_since, cooldown = {}, {}, {}
    print(f"failback={failback} auto_reinit={auto_reinit} ưu tiên={pref} ổn định={stable}s", flush=True)
    while True:
        now = time.time()
        for s in SCOPES:
            c = cluster(s)
            if not c:
                continue
            members = c.get("members", [])
            cur = next((m["name"] for m in members if m.get("role") == "leader"), None)
            if not cur:
                continue
            # Bản sao đứng quá lâu -> dựng lại từ máy chính
            for m in members:
                if m["name"] == cur or m.get("role") == "leader":
                    continue
                if m.get("state") in ("stopped", "start failed", "crashed"):
                    bad_since.setdefault(m["name"], now)
                    if auto_reinit and now - bad_since[m["name"]] >= reinit_after and now >= cooldown.get(m["name"], 0):
                        code, body = http(f"http://{m['name']}:8008/reinitialize", "POST", {"force": True}, timeout=30)
                        print(f"{time.strftime('%H:%M:%S')} {s}: {m['name']} đứng {int(now - bad_since[m['name']])}s -> dựng lại ({code})", flush=True)
                        cooldown[m["name"]] = now + 600
                        bad_since.pop(m["name"], None)
                else:
                    bad_since.pop(m["name"], None)
            # Trả bản chính về máy ưu tiên
            want = pref.get(s)
            if not failback or not want or cur == want:
                ok_since.pop(s, None)
                continue
            cand = next((m for m in members if m["name"] == want), None)
            lag = cand.get("lag") if cand else None
            healthy = cand and cand.get("state") == "streaming" and isinstance(lag, int) and lag < 1048576
            if not healthy:
                ok_since.pop(s, None)
                continue
            ok_since.setdefault(s, now)
            if now - ok_since[s] < stable or now < cooldown.get(s, 0):
                continue
            code, body = http(f"http://{cur}:8008/switchover", "POST", {"leader": cur, "candidate": want}, timeout=60)
            print(f"{time.strftime('%H:%M:%S')} {s}: trả bản chính {cur} -> {want} ({code} {body.strip()[:80]})", flush=True)
            cooldown[s] = now + (120 if code == 200 else 60)
            ok_since.pop(s, None)
        time.sleep(15)


def connect(scope):
    key = scope.upper()
    dsn = dict(host=f"{scope}-db", port=5432, user=os.environ[f"PG_{key}_USER"],
               password=os.environ[f"PG_{key}_PASSWORD"], dbname=os.environ[f"PG_{key}_DB"], connect_timeout=2)
    try:
        import psycopg  # Patroni 4 dùng psycopg 3 nếu có
        return psycopg.connect(**dsn, autocommit=True)
    except ImportError:
        import psycopg2
        c = psycopg2.connect(**dsn)
        c.autocommit = True
        return c


def cmd_writer(scope, seconds):
    """Ghi qua HAProxy <scope>-db:5432 (luôn tới máy chính hiện tại). Mỗi lần ghi là một giao dịch đã commit:
    với synchronous_mode quorum, commit chỉ trả về khi ít nhất một bản sao đã nhận WAL."""
    table = "demo_failover_probe"
    conn = None
    i, end = 0, time.time() + seconds
    acks, errs = [], []
    while time.time() < end:
        i += 1
        t = time.time()
        try:
            if conn is None:
                conn = connect(scope)
                conn.cursor().execute(f"create table if not exists {table}(v bigint primary key, at timestamptz default now())")
            conn.cursor().execute(f"insert into {table}(v) values (%s)", (i,))
            acks.append((i, t))
            print(f"ack {i} {t:.1f}", flush=True)
        except Exception as e:
            errs.append((i, t))
            print(f"err {i} {t:.1f} {str(e).splitlines()[0][:100] if str(e) else type(e).__name__}", flush=True)
            try:
                conn and conn.close()
            except Exception:
                pass
            conn = None
            time.sleep(0.5)
        time.sleep(0.3)
    # RTO: khoảng dài nhất giữa lần lỗi đầu tiên của một đợt gián đoạn và lần ghi được ngay sau đó
    rto, first_err = 0.0, None
    for kind, (_, t) in sorted([("e", x) for x in errs] + [("a", x) for x in acks], key=lambda k: k[1][1]):
        if kind == "e" and first_err is None:
            first_err = t
        elif kind == "a" and first_err is not None:
            rto = max(rto, t - first_err)
            first_err = None
    # RPO: mọi dòng đã nhận 'ack' phải còn trên máy chính hiện tại
    lost = None
    for _ in range(30):
        try:
            c = connect(scope)
            cur = c.cursor()
            cur.execute(f"select v from {table}")
            have = {r[0] for r in cur.fetchall()}
            lost = sum(1 for v, _ in acks if v not in have)
            cur.execute(f"drop table {table}")
            c.close()
            break
        except Exception:
            time.sleep(2)
    print(f"KẾT QUẢ scope={scope} ghi_được={len(acks)} lỗi={len(errs)} RTO={rto:.1f}s "
          f"mất_dòng_đã_xác_nhận={'không đo được' if lost is None else lost}", flush=True)
    return 0 if (lost == 0) else 1


def main(argv):
    if not argv:
        print(__doc__)
        return 2
    cmd = argv[0]
    if cmd == "status":
        cmd_status()
        return 0
    if cmd == "rebalance":
        return cmd_rebalance("--dry-run" in argv)
    if cmd == "leader":
        print(leader(argv[1]) or "")
        return 0
    if cmd == "watch":
        cmd_watch()
        return 0
    if cmd == "reinit":
        # Dựng lại một BẢN SAO từ máy chính (xóa dữ liệu của riêng bản sao đó). Từ chối nếu node là máy chính.
        node = argv[1]
        scope = node.rsplit("-pg-", 1)[0]
        if leader(scope) == node:
            print(f"{node} đang là máy chính: không dựng lại")
            return 1
        code, body = http(f"http://{node}:8008/reinitialize", "POST", {"force": True}, timeout=30)
        print(f"{node}: dựng lại -> HTTP {code} {body.strip()[:120]}")
        return 0 if code == 200 else 1
    if cmd == "writer":
        a = dict(zip(argv[1::2], argv[2::2]))
        return cmd_writer(a["--scope"], float(a.get("--seconds", 60)))
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
