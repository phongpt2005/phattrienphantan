#!/usr/bin/env python3
"""
BỘ TỰ CO GIÃN BACKEND PHÒNG BAN cho cụm 3 máy (chạy trên máy điều khiển cụm, gọi lệnh docker; KHÔNG mount docker.sock
vào container nào). Gọi qua scripts/swarm/48-co-gian-phong.sh.

Mỗi phòng có 3 service dms-<mã>_dept-<mã>-<n>, service thứ n ghim ở máy n. Bộ co giãn chỉ đổi số bản của các service này:
  - Tối thiểu 1 bản mỗi máy (tổng 3 bản mỗi phòng, như bố trí gốc). Không bao giờ hạ dưới mức này.
  - Đông: trung bình mỗi bản đang xử lý >= UP_INFLIGHT yêu cầu, hoặc vòng lặp sự kiện trễ >= UP_LAG giây, liên tiếp
    UP_CHECKS lần đo -> thêm 1 bản ở máy còn nhiều bộ nhớ trống nhất (trống >= MIN_FREE_MB), tối đa MAX_PER_MACHINE
    bản mỗi máy và MAX_TOTAL bản mỗi phòng.
  - Thưa: mỗi bản xử lý < DOWN_INFLIGHT yêu cầu và vòng lặp không trễ, liên tục DOWN_AFTER giây -> bớt 1 bản thêm
    (ở máy ít bộ nhớ trống nhất). Bớt khi gần như không có yêu cầu, nên không cắt ngang lượt tải nào.
  - Service đang 0 bản (người vận hành cố ý tắt, vd cảnh demo phòng sập) thì không đụng tới.
  - Đông nhưng đang lỗi 5xx > MAX_ERR_RATE/giây (lỗi ở phía sau, vd CSDL đang đổi bản chính): không thêm bản.
Số đo đọc từ Prometheus của cụm (dms_dept_* do từng bản backend xuất ra; node_memory_* của từng máy).
Có thể cài trên cả 3 máy điều khiển: chỉ máy có nhãn nhỏ nhất (m1 < m2 < m3) đang sống mới ra quyết định, máy khác chờ.

Lệnh: chay | trang-thai
"""
import json
import os
import subprocess
import sys
import time
import urllib.parse
import urllib.request

INTERVAL = int(os.environ.get("INTERVAL", "10"))
UP_INFLIGHT = float(os.environ.get("UP_INFLIGHT", "3"))
UP_LAG = float(os.environ.get("UP_LAG", "0.2"))
UP_CHECKS = int(os.environ.get("UP_CHECKS", "2"))
DOWN_INFLIGHT = float(os.environ.get("DOWN_INFLIGHT", "0.5"))
DOWN_AFTER = int(os.environ.get("DOWN_AFTER", "90"))
COOLDOWN = int(os.environ.get("COOLDOWN", "30"))
MAX_PER_MACHINE = int(os.environ.get("MAX_PER_MACHINE", "2"))
MAX_TOTAL = int(os.environ.get("MAX_TOTAL", "6"))
MIN_FREE_MB = int(os.environ.get("MIN_FREE_MB", "1200"))
MAX_ERR_RATE = float(os.environ.get("MAX_ERR_RATE", "0.5"))  # lỗi 5xx/giây: quá mức này thì lỗi ở phía sau, không thêm bản
PROM_PORT = os.environ.get("PROM_PORT", "19090")
PROM = f"http://127.0.0.1:{PROM_PORT}"
SIDECAR = "dms-co-gian-prom"


def log(msg):
    print(time.strftime("%H:%M:%S"), msg, flush=True)


def sh(*args, check=False):
    r = subprocess.run(args, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError(r.stderr.strip())
    return r.stdout.strip() if r.returncode == 0 else ""


def ensure_sidecar():
    """Cổng 127.0.0.1:PROM_PORT tới Prometheus trong mạng overlay (Prometheus không công bố cổng ra ngoài)."""
    if sh("docker", "inspect", "-f", "{{.State.Running}}", SIDECAR) == "true":
        return
    sh("docker", "rm", "-f", SIDECAR)
    sh("docker", "run", "-d", "--restart", "unless-stopped", "--name", SIDECAR, "--network", "dms-net",
       "-p", f"127.0.0.1:{PROM_PORT}:9090", "alpine/socat:1.8.0.0",
       "tcp-listen:9090,fork,reuseaddr", "tcp:prometheus:9090")
    time.sleep(2)


def prom(q):
    url = f"{PROM}/api/v1/query?" + urllib.parse.urlencode({"query": q})
    try:
        with urllib.request.urlopen(url, timeout=5) as r:
            d = json.load(r)
        return [(x["metric"], float(x["value"][1])) for x in d.get("data", {}).get("result", [])]
    except Exception:
        return None


def machines():
    """{nhãn máy: (trạng thái, là manager, là máy này)} của các node trong cụm."""
    out = {}
    for line in sh("docker", "node", "ls", "--format", "{{.ID}} {{.Self}}").splitlines():
        nid, me = line.split()
        info = sh("docker", "node", "inspect", nid, "--format",
                  '{{index .Spec.Labels "machine"}} {{.Status.State}} {{.Spec.Availability}} {{.Spec.Role}}')
        if not info:
            continue
        p = info.split()
        if len(p) == 4 and p[0]:
            out[p[0]] = {"ready": p[1] == "ready" and p[2] == "active", "manager": p[3] == "manager", "self": me == "true"}
    return out


def acting(ms):
    live = sorted(m for m, v in ms.items() if v["manager"] and v["ready"])
    return bool(live) and ms[live[0]]["self"]


def departments():
    """{mã thường: {n: (tên service, số bản)}}"""
    deps = {}
    names = sh("docker", "service", "ls", "--format", "{{.Name}} {{.Replicas}}").splitlines()
    for line in names:
        name, rep = line.split()[:2]
        # dms-hr_dept-hr-1
        if not name.startswith("dms-") or "_dept-" not in name:
            continue
        stack, svc = name.split("_", 1)
        lc = stack[4:]
        if not svc.startswith(f"dept-{lc}-"):
            continue
        n = svc.rsplit("-", 1)[1]
        if n not in ("1", "2", "3"):
            continue
        want = sh("docker", "service", "inspect", name, "--format", "{{.Spec.Mode.Replicated.Replicas}}")
        deps.setdefault(lc, {})[n] = (name, int(want or 0))
    return deps


def free_mb():
    rows = prom("node_memory_MemAvailable_bytes") or []
    return {m.get("machine"): v / 1048576 for m, v in rows if m.get("machine")}


def load(code):
    inflight = prom(f'sum(dms_dept_inflight_requests{{dept="{code}"}})')
    live = prom(f'count(dms_dept_inflight_requests{{dept="{code}"}})')
    lag = prom(f'max(dms_dept_event_loop_lag_seconds{{dept="{code}"}})')
    rps = prom(f'sum(rate(dms_dept_requests_total{{dept="{code}"}}[30s]))')
    err = prom(f'sum(rate(dms_dept_responses_5xx_total{{dept="{code}"}}[30s]))')
    if not inflight or not live:
        return None
    return {"inflight": inflight[0][1], "live": int(live[0][1]), "lag": lag[0][1] if lag else 0.0,
            "rps": rps[0][1] if rps else 0.0, "err": err[0][1] if err else 0.0}


def scale(name, n):
    sh("docker", "service", "scale", "-d", f"{name}={n}")


def run():
    hot, cold_since, last_change = {}, {}, {}
    log(f"bộ tự co giãn chạy: thêm khi >= {UP_INFLIGHT} yêu cầu/bản hoặc trễ >= {UP_LAG}s ({UP_CHECKS} lần đo), "
        f"bớt khi < {DOWN_INFLIGHT} yêu cầu/bản trong {DOWN_AFTER}s; tối thiểu 1 bản mỗi máy, tối đa {MAX_PER_MACHINE}/máy, {MAX_TOTAL}/phòng")
    was_acting = None
    while True:
        try:
            ms = machines()
            act = acting(ms)
            if act != was_acting:
                log("máy này ra quyết định co giãn" if act else "máy khác đang ra quyết định co giãn: máy này chờ")
                was_acting = act
            if not act:
                time.sleep(INTERVAL)
                continue
            ensure_sidecar()
            mem = free_mb()
            now = time.time()
            for lc, svcs in sorted(departments().items()):
                code = lc.upper()
                if len(svcs) < 3 or any(r == 0 for _, r in svcs.values()):
                    hot[lc] = 0
                    cold_since.pop(lc, None)
                    continue  # phòng đang bị tắt có chủ đích hoặc chưa đủ 3 service: không đụng
                total = sum(r for _, r in svcs.values())
                L = load(code)
                if L is None:
                    continue
                per = L["inflight"] / max(L["live"], 1)
                busy = per >= UP_INFLIGHT or L["lag"] >= UP_LAG
                # Thưa: gần như không có yêu cầu đang xử lý. Độ trễ vòng lặp lúc rảnh vốn dao động 20-50 ms (độ phân giải
                # đo 20 ms), nên chỉ đòi dưới một nửa ngưỡng "đông" để đồng hồ "thưa" không bị đếm lại vô cớ.
                idle = per < DOWN_INFLIGHT and L["lag"] < UP_LAG / 2
                hot[lc] = hot.get(lc, 0) + 1 if busy else 0
                if not idle:
                    cold_since.pop(lc, None)
                else:
                    cold_since.setdefault(lc, now)
                since = now - last_change.get(lc, 0)
                desc = f"{per:.1f} yêu cầu đang xử lý/bản, {L['rps']:.1f} yêu cầu/s, trễ {L['lag'] * 1000:.0f} ms, lỗi {L['err']:.1f}/s"
                if busy and L["err"] > MAX_ERR_RATE:
                    # Yêu cầu dồn lại vì phía sau lỗi (vd CSDL đang đổi bản chính): thêm bản chỉ tốn bộ nhớ, không giúp gì
                    if hot[lc] == UP_CHECKS:
                        log(f"{code}: ĐÔNG nhưng đang lỗi máy chủ ({desc}): lỗi ở phía sau, không thêm bản")
                    hot[lc] = min(hot[lc], UP_CHECKS)
                elif hot[lc] >= UP_CHECKS and total < MAX_TOTAL and since >= COOLDOWN:
                    cands = [(mem.get(f"m{n}", 0), n, name, r) for n, (name, r) in svcs.items()
                             if r < MAX_PER_MACHINE and ms.get(f"m{n}", {}).get("ready") and mem.get(f"m{n}", 0) >= MIN_FREE_MB]
                    if cands:
                        _, n, name, r = max(cands)
                        scale(name, r + 1)
                        last_change[lc] = now
                        hot[lc] = 0
                        log(f"{code}: ĐÔNG ({desc}) -> thêm 1 bản ở máy {n}: {total} -> {total + 1} bản")
                    elif hot[lc] == UP_CHECKS:
                        log(f"{code}: ĐÔNG ({desc}) nhưng không máy nào đủ bộ nhớ trống ({MIN_FREE_MB} MB) hoặc đã tối đa: giữ {total} bản")
                elif lc in cold_since and now - cold_since[lc] >= DOWN_AFTER and total > 3 and since >= COOLDOWN:
                    cands = [(mem.get(f"m{n}", 0), n, name, r) for n, (name, r) in svcs.items() if r > 1]
                    _, n, name, r = min(cands)
                    scale(name, r - 1)
                    last_change[lc] = now
                    log(f"{code}: THƯA ({desc}) -> bớt 1 bản ở máy {n}: {total} -> {total - 1} bản")
                    # vẫn thưa thì bớt tiếp sau COOLDOWN, không phải chờ lại đủ DOWN_AFTER
        except Exception as e:  # không để một lỗi tạm thời (mất manager, Prometheus khởi động lại) làm dừng bộ co giãn
            log(f"lỗi tạm thời: {e}")
        time.sleep(INTERVAL)


def status():
    ensure_sidecar()
    mem = free_mb()
    ms = machines()
    print("Máy: " + "  ".join(f"{m} {'sống' if v['ready'] else 'TẮT'} trống {mem.get(m, 0):.0f} MB" for m, v in sorted(ms.items())))
    for lc, svcs in sorted(departments().items()):
        L = load(lc.upper())
        per_m = " ".join(f"m{n}:{r}" for n, (_, r) in sorted(svcs.items()))
        total = sum(r for _, r in svcs.values())
        if L:
            print(f"{lc.upper():6} {total} bản ({per_m})  đang xử lý {L['inflight']:.0f}  {L['rps']:.1f} yêu cầu/s  trễ {L['lag'] * 1000:.0f} ms  bản báo số đo {L['live']}")
        else:
            print(f"{lc.upper():6} {total} bản ({per_m})  chưa có số đo")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "chay":
        run()
    elif cmd == "trang-thai":
        status()
    else:
        print(__doc__)
