#!/usr/bin/env python3
"""spec.py v1.0 - the server specifications of aws/aws-server.sh: aws/specs/<name>.json, read and checked.

  python3 aws/spec.py list DIR        one line per valid spec: <name><TAB><description>; an invalid one: an error, exit 2
  python3 aws/spec.py show FILE       the spec as KEY=VALUE lines for the shell (REGION, ZONE, TYPE, IMAGE_PARAM,
                                      DISK, DISK_TYPE, DISK_KMS, VPC_CIDR, SUBNET_CIDR, SSH_PORT, VPN_PORTS, DESCRIPTION)
diskEncrypted must be true (the disk is always encrypted); diskKmsKey ("aws/ebs", AWS's
managed key, printed as an empty DISK_KMS; or a key id, alias/<name> or a KMS key ARN of the account).

Every key is required and typed; an unknown key or a wrong type is refused with the key named (a typo must fail, not
fall back to a default). Values are checked to a safe form before they reach the shell (no spaces, quotes or $ in
anything but the description, which is printed only). Standard library only. Tested by tools/test/test-aws-server.sh.
"""
from __future__ import annotations

import ipaddress
import json
import re
import sys
from pathlib import Path
from typing import Any

KEYS: dict[str, type] = {
    "description": str, "region": str, "zone": str, "instanceType": str, "image": dict, "diskGiB": int,
    "diskType": str, "diskEncrypted": bool, "diskKmsKey": str, "vpcCidr": str, "subnetCidr": str, "sshPort": int, "vpnPorts": list,
}
IMAGE_KEYS: dict[str, type] = {"distribution": str, "release": str, "arch": str}
SAFE = re.compile(r"^[A-Za-z0-9._-]+$")


class SpecError(Exception):
    pass


def need(cond: bool, msg: str) -> None:
    if not cond:
        raise SpecError(msg)


def typed(obj: dict[str, Any], keys: dict[str, type], where: str) -> None:
    unknown = sorted(set(obj) - set(keys))
    need(not unknown, f"{where}: unknown key(s) {', '.join(unknown)} (accepted: {', '.join(keys)})")
    for k, t in keys.items():
        need(k in obj, f"{where}: missing key {k}")
        v = obj[k]
        need(isinstance(v, t) and not (t is int and isinstance(v, bool)), f"{where}: {k} must be {t.__name__}")


def port(v: Any, key: str) -> int:
    need(isinstance(v, int) and not isinstance(v, bool) and 1 <= v <= 65535, f"{key}: {v!r} is not a port")
    return int(v)


def load(path: Path) -> dict[str, str]:
    try:
        spec = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as e:
        raise SpecError(f"cannot read: {e}") from e
    need(isinstance(spec, dict), "the top level must be an object")
    typed(spec, KEYS, "spec")
    typed(spec["image"], IMAGE_KEYS, "image")
    for k in ("region", "zone", "instanceType", "diskType"):
        need(bool(SAFE.match(spec[k])), f"{k}: {spec[k]!r} has characters other than letters, digits, . _ -")
    img = spec["image"]
    need(img["distribution"] == "ubuntu", "image.distribution: only ubuntu is supported (the server scripts)")
    need(bool(re.match(r"^\d\d\.\d\d$", img["release"])), "image.release: like 24.04")
    need(img["arch"] in ("amd64", "arm64"), "image.arch: amd64 or arm64")
    need(8 <= spec["diskGiB"] <= 100, "diskGiB: 8 to 100")
    need(spec["diskType"] in ("gp3", "gp2"), "diskType: gp3 or gp2")
    need(spec["diskEncrypted"] is True, "diskEncrypted: must be true (an unencrypted disk is refused)")
    kms = spec["diskKmsKey"]
    need(kms == "aws/ebs" or bool(re.match(r"^(alias/[A-Za-z0-9/_-]+|[0-9a-f-]{36}|arn:aws:kms:[a-z0-9-]+:\d{12}:(key|alias)/[A-Za-z0-9/_-]+)$", kms)),
         "diskKmsKey: aws/ebs, a key id, alias/<name> or a KMS key ARN")
    vpc = ipaddress.ip_network(spec["vpcCidr"], strict=True) if "/" in spec["vpcCidr"] else None
    sub = ipaddress.ip_network(spec["subnetCidr"], strict=True) if "/" in spec["subnetCidr"] else None
    need(isinstance(vpc, ipaddress.IPv4Network) and vpc.is_private, "vpcCidr: a private IPv4 network a.b.c.d/nn")
    need(isinstance(sub, ipaddress.IPv4Network) and vpc is not None and sub.subnet_of(vpc), "subnetCidr: inside vpcCidr")
    ssh = port(spec["sshPort"], "sshPort")
    vpn = [port(p, "vpnPorts") for p in spec["vpnPorts"]]
    need(len(vpn) >= 1 and len(set(vpn)) == len(vpn) and ssh not in vpn, "vpnPorts: one or more, distinct, not the SSH port")
    param = f"/aws/service/canonical/ubuntu/server/{img['release']}/stable/current/{img['arch']}/hvm/ebs-gp3/ami-id"
    return {
        "DESCRIPTION": " ".join(spec["description"].split()), "REGION": spec["region"], "ZONE": spec["zone"],
        "TYPE": spec["instanceType"], "IMAGE_PARAM": param, "DISK": str(spec["diskGiB"]), "DISK_TYPE": spec["diskType"], "DISK_KMS": "" if kms == "aws/ebs" else kms,
        "VPC_CIDR": str(vpc), "SUBNET_CIDR": str(sub), "SSH_PORT": str(ssh), "VPN_PORTS": " ".join(map(str, vpn)),
    }


def main(argv: list[str]) -> int:
    if len(argv) != 3 or argv[1] not in ("list", "show"):
        print("usage: spec.py list DIR | show FILE", file=sys.stderr)
        return 2
    try:
        if argv[1] == "show":
            for k, v in load(Path(argv[2])).items():
                print(f"{k}={v}")
            return 0
        files = sorted(Path(argv[2]).glob("*.json"))
        need(bool(files), f"no specification (*.json) in {argv[2]}")
        for f in files:
            try:
                print(f"{f.stem}\t{load(f)['DESCRIPTION']}")
            except SpecError as e:
                raise SpecError(f"{f.name}: {e}") from e
        return 0
    except (SpecError, ValueError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
