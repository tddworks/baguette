#!/usr/bin/env python3
"""Provision optional build resources without logging identity material."""
import argparse
import base64
import os
from pathlib import Path
import sys


def stage(destination, environment):
    source = environment.get('BAGUETTE_CARPLAY_BUNDLE_IDENTITY_DIR')
    encoded = [environment.get(name) for name in (
        'BAGUETTE_CARPLAY_IDENTITY_PK8_BASE64', 'BAGUETTE_CARPLAY_CERTIFICATE_P7B_BASE64')]
    names = ('identity.pk8', 'certificate.p7b')
    if not source and not any(encoded):
        return
    if source and any(encoded):
        raise ValueError('Choose an identity directory or release identity variables, not both')
    if source:
        paths = [Path(source) / name for name in names]
        if any(not path.is_file() or not 0 < path.stat().st_size <= 65000 for path in paths):
            raise ValueError('The identity directory must contain both identity files, each at most 65000 bytes')
        payloads = [path.read_bytes() for path in paths]
    else:
        if not all(encoded):
            raise ValueError('Both release identity variables must be provided')
        try:
            payloads = [base64.b64decode(value, validate=True) for value in encoded]
        except ValueError:
            raise ValueError('Release identity variables must be valid base64') from None
    if any(not 0 < len(payload) <= 65000 for payload in payloads):
        raise ValueError('Each identity file must contain 1–65000 bytes')
    destination.mkdir(parents=True, exist_ok=True)
    for name, payload in zip(names, payloads):
        path = destination / name
        path.write_bytes(payload)
        path.chmod(0o600)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--destination', type=Path, default=Path(__file__).resolve().parent.parent
                        / 'Sources/Baguette/Resources/CarPlayIdentity')
    try:
        stage(parser.parse_args().destination, os.environ)
    except (OSError, ValueError) as error:
        # OS errors identify the failed file; never include file contents.
        print(f'CarPlay identity staging failed: {error}', file=sys.stderr)
        sys.exit(1)
