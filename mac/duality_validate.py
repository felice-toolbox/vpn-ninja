"""Guest worker for duality-validate.sh. Only fixed labels and counts go to stdout.
With "transfer", one passing link and its exit address go to stderr, the private stream."""
import base64
import http.client
import ipaddress
import json
import os
import resource
import socket
import subprocess
import sys
import time
import uuid
from urllib.parse import urlsplit

TYPES = {'vless': 'vless', 'trojan': 'trojan', 'ss': 'shadowsocks',
         'vmess': 'vmess', 'hysteria2': 'hysteria2'}
TRANSPORTS = {'tcp', 'ws', 'grpc', 'http', 'httpupgrade', 'quic', 'xhttp'}
LIMIT = 4 * 1024 * 1024
ENGINE = ['./musl', '--library-path', '.', './sing-box']


def public_host(host):
    if not host:
        return False
    answers = socket.getaddrinfo(host, None, type=socket.SOCK_STREAM)
    addresses = [ipaddress.ip_address(a[4][0]) for a in answers]
    return bool(addresses) and all(a.is_global and not a.is_multicast for a in addresses)


def fetch(url):
    # Match router.sh 1.0.0's query and user agent. Never redirect a private request.
    if any(ord(c) < 33 for c in url):
        raise ValueError()
    parsed = urlsplit(url)
    if (parsed.scheme != 'https' or parsed.username is not None or
            not parsed.path.startswith('/v1/sub/') or not parsed.path[8:] or
            parsed.port not in (None, 443) or not public_host(parsed.hostname)):
        raise ValueError()
    conn = http.client.HTTPSConnection(parsed.hostname, timeout=15)
    try:
        conn.request('GET', parsed.path + '?format=links',
                     headers={'User-Agent': 'duality-router/1.0.0 (OpenWrt)'})
        response = conn.getresponse()
        if response.status != 200:
            print(f'subscription_http={int(response.status)}')
            raise ValueError()
        data = response.read(LIMIT + 1)
        if len(data) > LIMIT:
            raise ValueError()
        return data
    finally:
        conn.close()


def profiles(data):
    prefixes = tuple(key + '://' for key in TYPES)
    if b'://' not in data:
        data = base64.b64decode(b''.join(data.split()), validate=True)
    rows = [s for s in data.decode().splitlines() if s]
    links = [s for s in rows if s.startswith(prefixes) and s.partition('://')[2]]
    if not links or len(links) > 128 or any(len(s) > 65536 for s in links):
        raise ValueError()
    return links, len(rows) - len(links)


def decode(link):
    result = subprocess.run([*ENGINE, 'tools', 'decode-link'], input=(link + '\n').encode(),
                            capture_output=True, check=True, timeout=10)
    outbound = json.loads(result.stdout)
    if outbound.get('type') != TYPES[link.partition('://')[0]]:
        raise ValueError()
    if b'warning:' in result.stderr.lower():
        raise ValueError()  # a dropped option needs review
    return outbound


def config(outbounds, port):
    return {'log': {'disabled': True},
            'inbounds': [{'type': 'mixed', 'listen': '127.0.0.1', 'listen_port': port}],
            'outbounds': outbounds, 'route': {'final': outbounds[0]['tag']}}


def engine(action, cfg):
    # Anonymous Linux memory descriptor. The engine never sees secrets in argv or on disk.
    with os.fdopen(os.memfd_create('config'), 'w+b') as file:
        file.write(json.dumps(cfg).encode())
        file.seek(0)
        fd = file.fileno()
        return subprocess.Popen([*ENGINE, action, '-c', f'/proc/self/fd/{fd}'],
                                pass_fds=(fd,), stdin=subprocess.DEVNULL,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def config_ok(outbounds):
    with engine('check', config(outbounds, 1080)) as proc:
        try:
            return proc.wait(timeout=10) == 0
        except subprocess.TimeoutExpired:
            proc.kill()
            return False


def https(url, port):
    options = ['--noproxy', '*'] if not port else [
        '--noproxy', '', '--proxy', f'socks5h://127.0.0.1:{port}']
    result = subprocess.run(['curl', '-q', '-s', '--max-time', '10', '--max-filesize', '1024',
                             '-w', '%{http_code}', *options, url], capture_output=True, timeout=15)
    if result.returncode:
        return b'', b''
    return result.stdout[-3:], result.stdout[:-3].strip()


def probe(outbound=None):
    proc = None
    port = None
    try:
        if outbound:
            with socket.socket() as sock:
                sock.bind(('127.0.0.1', 0))
                port = sock.getsockname()[1]
            proc = engine('run', config([outbound], port))
            for _ in range(60):
                if proc.poll() is not None:
                    return False, None
                try:
                    with socket.create_connection(('127.0.0.1', port), timeout=0.1):
                        break
                except OSError:
                    time.sleep(0.05)
            else:
                return False, None
        status, _ = https('https://www.gstatic.com/generate_204', port)
        code, body = https('https://api.ipify.org', port)
        try:
            ip = ipaddress.IPv4Address(body.decode()) if code == b'200' else None
        except ValueError:
            ip = None
        return status == b'204', ip if ip and ip.is_global else None
    finally:
        if proc is not None:
            if proc.poll() is None:
                proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()


def compare_exit(before, after):
    if not before or not after:
        return 'unknown'
    return 'same' if before == after else 'changed'


def label(value):
    return 'ok' if value else 'failed'


def validate(links, live, baseline=None, keep=None):
    checked, passed = [], 0
    for i, link in enumerate(links, 1):
        row = f'profile={i:02d}'
        stage = 'decode'
        try:
            ob = decode(link)
            ob['tag'] = f'profile-{i}'
            protocol = ob['type'] if ob['type'] in TYPES.values() else 'other'
            transport = ob.get('transport', {}).get('type', 'tcp')
            tls = ob.get('tls', {})
            security = 'reality' if tls.get('reality', {}).get('enabled') else (
                'tls' if tls.get('enabled') else 'none')
            row += f" {protocol} transport={transport if transport in TRANSPORTS else 'other'} security={security}"
            stage = 'config'
            if not config_ok([ob]):
                raise ValueError()
            row += ' config=ok'
            checked.append(ob)
            if live:
                stage = 'endpoint'
                if tls.get('insecure') or not public_host(ob.get('server')):
                    raise ValueError()
                stage = 'traffic'
                ok, address = probe(ob)
                change = compare_exit(baseline, address)
                row += f' https204={label(ok)} exit_ipv4={change}'
                passed += int(ok and change == 'changed')
                if keep is not None and ok and change == 'changed' and protocol == 'trojan':
                    keep.append((i, link, address))
        except Exception:
            # Exceptions can contain server names, URLs or decoded config.
            row += f' {stage}=failed'
        print(row, flush=True)
    group = True
    if len(checked) > 1:
        auto = {'type': 'urltest', 'tag': 'auto', 'outbounds': [o['tag'] for o in checked]}
        group = config_ok([auto, *checked])
        print(f'urltest_config={label(group)} members={len(checked)}')
    print(f'profiles={len(links)} config_ok={len(checked)} traffic_ok={passed if live else "skipped"}')
    return group and len(checked) == len(links) and (not live or passed == len(links))


def offer(links, control_ok, baseline, private):
    """Validate, then hand the first fully passing Trojan link and its exit address to the private stream only."""
    kept = []
    validate(links, True, baseline, kept)
    if not (control_ok and kept):
        print('selected=none', flush=True)
        return False
    number, link, address = kept[0]
    print(f'selected={number:02d}', flush=True)
    private.write(f'PRIVATE-LINK={link}\nPRIVATE-EXIT={address}\n')
    private.flush()
    return True


def main(mode, transfer=False):
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    if mode in ('fixture', 'control'):
        links = ['vless' + f'://{uuid.uuid4()}@192.0.2.1:443?security=tls&sni=example.invalid&type={t}'
                 for t in ('ws', 'xhttp')]
        body = '\r\n'.join(links).encode()
        if profiles(body) != profiles(base64.b64encode(body)) or not validate(links, False):
            return False
        if mode == 'fixture':
            return True
    elif mode == 'live':
        url = sys.stdin.buffer.read(8193).strip()
        if not url or len(url) > 8192:
            print('subscription_input=missing_or_invalid')
            return False
        try:
            body = fetch(url.decode())
        except Exception:
            print('subscription_fetch=failed')
            return False
        try:
            links, ignored = profiles(body)
        except Exception:
            print('subscription_format=unsupported_or_empty')
            return False
        print(f'subscription=received recognized={len(links)} ignored={ignored}', flush=True)
    else:
        return False
    ok, before = probe()
    print(f'baseline_https204={label(ok)} baseline_ipv4={label(before)}', flush=True)
    if mode == 'control':
        via, after = probe({'type': 'direct', 'tag': 'control'})
        change = compare_exit(before, after)
        print(f'loopback_direct_https204={label(via)} exit_ipv4={change}')
        return ok and via and change == 'same'
    if transfer:
        return offer(links, ok, before, sys.stderr)
    return validate(links, True, before) and ok and not ignored


if __name__ == '__main__':
    try:
        sys.exit(0 if main(sys.argv[1], sys.argv[2:] == ['transfer']) else 1)
    except Exception:
        print('validator=failed')
        sys.exit(2)
