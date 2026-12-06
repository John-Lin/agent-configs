# /// script
# requires-python = ">=3.11"
# dependencies = ["simplejson==3.20.2"]
# ///

"""Sync Pi's shared package declarations, not instructions or installed resources."""

import errno
import os
import signal
import stat
import subprocess
import sys
from contextlib import ExitStack
from decimal import Decimal, DecimalException
from pathlib import Path
from tempfile import NamedTemporaryFile, TemporaryDirectory
from typing import NamedTuple

import simplejson

REPO_ROOT = Path(__file__).resolve().parent.parent
MANIFEST = REPO_ROOT / "pi/packages.json"
PACKAGE_FILTERS = ("extensions", "skills", "prompts", "themes")


class SyncError(Exception):
    pass


class Snapshot(NamedTuple):
    contents: bytes
    mode: int


def valid_source(value):
    return isinstance(value, str) and bool(value.strip())


def valid_package(value):
    if isinstance(value, str):
        return valid_source(value)
    if not isinstance(value, dict) or not valid_source(value.get("source")):
        return False
    if "autoload" in value and not isinstance(value["autoload"], bool):
        return False
    return all(
        isinstance(value[key], list)
        and all(isinstance(item, str) for item in value[key])
        for key in PACKAGE_FILTERS
        if key in value
    )


def valid_packages(value):
    return isinstance(value, list) and all(valid_package(item) for item in value)


def read_json(contents):
    # Parse all numbers without rounding or discarding the sign of integer -0.
    return simplejson.loads(
        contents.decode("utf-8"), use_decimal=True, parse_int=Decimal, allow_nan=False
    )


def format_json(value, *, sort_keys=False):
    text = simplejson.dumps(
        value,
        indent=2,
        ensure_ascii=False,
        use_decimal=True,
        allow_nan=False,
        sort_keys=sort_keys,
    )
    return (text + "\n").encode("utf-8", errors="backslashreplace")


def json_equal(left, right):
    # JSON booleans are not numbers, even though Python compares True == 1.
    if isinstance(left, bool) or isinstance(right, bool):
        return left is right
    if isinstance(left, list) and isinstance(right, list):
        return len(left) == len(right) and all(
            json_equal(a, b) for a, b in zip(left, right)
        )
    if isinstance(left, dict) and isinstance(right, dict):
        return left.keys() == right.keys() and all(
            json_equal(left[key], right[key]) for key in left
        )
    return left == right


def read_manifest():
    try:
        packages = read_json(MANIFEST.read_bytes())
        if not valid_packages(packages):
            raise ValueError("expected an array of valid Pi packages")
    except (OSError, ValueError, DecimalException, RecursionError) as error:
        raise SyncError(f"Invalid package manifest: {MANIFEST}: {error}") from error
    return packages


def read_settings(target, snapshot):
    if snapshot is None:
        return {}
    try:
        settings = read_json(snapshot.contents)
        if not isinstance(settings, dict) or (
            "packages" in settings and not valid_packages(settings["packages"])
        ):
            raise ValueError("expected one settings object with valid Pi packages")
    except (ValueError, DecimalException, RecursionError) as error:
        raise SyncError(f"Invalid settings: {target}: {error}") from error
    return settings


def agent_directory():
    override = os.environ.get("PI_CODING_AGENT_DIR", "")
    if override and override != "~" and not override.startswith("~/"):
        return Path(override)
    home = os.environ.get("HOME")
    if not home:
        raise SyncError("HOME must be set")
    return Path(home + override[1:]) if override else Path(home) / ".pi/agent"


def read_target(target):
    unsafe = f"Refusing to sync a symlink or non-regular file: {target}"
    try:
        if not stat.S_ISREG(target.lstat().st_mode):
            raise SyncError(unsafe)
        # Do not follow links or block on a FIFO swapped in after the type check.
        fd = os.open(target, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return None
    except OSError as error:
        if error.errno == errno.ELOOP:
            raise SyncError(unsafe) from error
        raise
    with os.fdopen(fd, "rb") as file:
        mode = os.fstat(file.fileno()).st_mode
        if not stat.S_ISREG(mode):
            raise SyncError(unsafe)
        return Snapshot(file.read(), stat.S_IMODE(mode))


def show_diff(before, after, label):
    # Use the platform's unified diff, including its handling of missing newlines.
    with TemporaryDirectory() as directory:
        current = Path(directory) / "current"
        incoming = Path(directory) / "incoming"
        current.write_bytes(before)
        incoming.write_bytes(after)
        result = subprocess.run(
            [
                "diff",
                "-u",
                "-L",
                f"current {label}",
                "-L",
                f"incoming {label}",
                current,
                incoming,
            ],
            check=False,
        )
        if result.returncode not in (0, 1):
            raise SyncError(f"Unable to show diff for {label}")


def preview(settings, before, packages):
    values = read_settings(settings, before)
    current_packages = values.get("packages")
    if json_equal(current_packages, packages):
        return None

    values["packages"] = packages
    show_diff(
        format_json(current_packages, sort_keys=True) if before else b"",
        format_json(packages, sort_keys=True),
        f"{settings} (packages)",
    )
    return format_json(values)


def confirmed():
    print(
        "Apply these Pi configuration changes? [y/N] ",
        end="",
        file=sys.stderr,
        flush=True,
    )
    answer = sys.stdin.buffer.readline()
    print(file=sys.stderr)
    if not answer.endswith(b"\n"):
        print("No confirmation received; nothing changed.", file=sys.stderr)
        return False
    if answer[:-1].lower() not in (b"y", b"yes"):
        print("Declined; nothing changed.")
        return False
    return True


def check_unchanged(target, before):
    if read_target(target) != before:
        raise SyncError(f"{target} changed during sync; rerun to review the new diff.")


def apply_settings(settings, contents, before):
    settings.parent.mkdir(parents=True, exist_ok=True)
    with ExitStack() as cleanup:
        with NamedTemporaryFile(
            dir=settings.parent, prefix=f".{settings.name}.", delete=False
        ) as file:
            path = Path(file.name)
            cleanup.callback(path.unlink, missing_ok=True)
            file.write(contents)
            file.flush()
            if before is not None:
                os.fchmod(file.fileno(), before.mode)
        check_unchanged(settings, before)
        os.replace(path, settings)
        print(f"Updated {settings}")


def sync(args):
    if args not in ([], ["--yes"], ["--check"]):
        raise SyncError(f"Usage: {sys.argv[0]} [--yes | --check]")
    packages = read_manifest()
    if args == ["--check"]:
        return

    directory = agent_directory()
    settings = directory / "settings.json"
    before = read_target(settings)
    contents = preview(settings, before, packages)
    if contents is None:
        print(f"Pi configuration is already up to date in {directory}.")
    elif args == ["--yes"] or confirmed():
        apply_settings(settings, contents, before)


def interrupted(signum, _frame):
    raise SystemExit(128 + signum)


if __name__ == "__main__":
    os.umask(0o077)
    for signum in (signal.SIGHUP, signal.SIGINT, signal.SIGTERM):
        signal.signal(signum, interrupted)
    try:
        sync(sys.argv[1:])
    except (SyncError, OSError) as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)
