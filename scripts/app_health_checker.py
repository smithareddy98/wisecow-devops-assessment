#!/usr/bin/env python3
"""Application Health Checker.

Requests a URL and reports whether the application is UP or DOWN based on the
HTTP status code. Standard library only.

Usage:
    python3 app_health_checker.py https://example.com [more urls ...]
    python3 app_health_checker.py -t 5 -r 2 http://localhost:4499

Exit code: 0 if every URL is UP, 1 if any is DOWN.
"""
import argparse
import socket
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime


def check(url, timeout, retries, insecure):
    """Return (is_up, detail) for a URL."""
    ctx = None
    if insecure:
        import ssl
        ctx = ssl.create_default_context()
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE

    detail = "no attempt made"
    for attempt in range(1, retries + 2):
        start = time.monotonic()
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "app-health-checker/1.0"})
            with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
                code = resp.status
                ms = (time.monotonic() - start) * 1000
                # 2xx and 3xx mean the app answered correctly
                if 200 <= code < 400:
                    return True, f"HTTP {code} in {ms:.0f} ms"
                detail = f"HTTP {code}"
        except urllib.error.HTTPError as e:
            # urlopen raises for 4xx/5xx; those mean the app is reachable but unhealthy
            detail = f"HTTP {e.code} {e.reason}"
        except urllib.error.URLError as e:
            detail = f"unreachable ({e.reason})"
        except (socket.timeout, TimeoutError):
            detail = f"timed out after {timeout}s"
        except Exception as e:  # noqa: BLE001
            detail = f"error ({e})"
        if attempt <= retries:
            time.sleep(1)
    return False, detail


def main():
    p = argparse.ArgumentParser(description="Check whether web applications are up.")
    p.add_argument("urls", nargs="+", help="URL(s) to check")
    p.add_argument("-t", "--timeout", type=float, default=5, help="seconds per request (default 5)")
    p.add_argument("-r", "--retries", type=int, default=1, help="retries before declaring DOWN (default 1)")
    p.add_argument("-k", "--insecure", action="store_true", help="skip TLS verification (self-signed certs)")
    args = p.parse_args()

    if args.timeout <= 0:
        p.error("--timeout must be greater than zero")
    if args.retries < 0:
        p.error("--retries cannot be negative")

    for url in args.urls:
        if not url.startswith(("http://", "https://")):
            p.error(f"URL must start with http:// or https://: {url}")

    all_up = True
    for url in args.urls:
        up, detail = check(url, args.timeout, args.retries, args.insecure)
        status = "UP" if up else "DOWN"
        print(f"{datetime.now():%Y-%m-%d %H:%M:%S} [{status}] {url} - {detail}")
        all_up &= up
    sys.exit(0 if all_up else 1)


if __name__ == "__main__":
    main()
