# Check bench/authority.der with cryptography: parse, issuer name, validity, signature.
import importlib.metadata
from datetime import datetime, timezone
from time import perf_counter_ns

from cryptography import x509

ITERS = 5000
WARMUP = 1000
SAMPLES = 5
NOW = datetime.fromtimestamp(1_700_000_001, timezone.utc)


def check(der: bytes) -> int:
    cert = x509.load_der_x509_certificate(der)
    if cert.issuer != cert.subject:
        raise SystemExit("issuer")
    if NOW < cert.not_valid_before_utc or NOW > cert.not_valid_after_utc:
        raise SystemExit("validity")
    cert.verify_directly_issued_by(cert)
    return len(cert.tbs_certificate_bytes)


def median(values: list[int]) -> int:
    values.sort()
    return values[len(values) // 2]


def main() -> None:
    with open("bench/authority.der", "rb") as fh:
        der = fh.read()
    sink = check(der)
    for _ in range(WARMUP):
        sink += check(der)
    timings: list[int] = []
    for _ in range(SAMPLES):
        begin = perf_counter_ns()
        for _ in range(ITERS):
            sink += check(der)
        timings.append((perf_counter_ns() - begin) // ITERS)
    if sink == 0:
        raise SystemExit(1)
    version = importlib.metadata.version("cryptography")
    print(f"cryptography,{version},{median(timings)}", flush=True)


if __name__ == "__main__":
    main()
