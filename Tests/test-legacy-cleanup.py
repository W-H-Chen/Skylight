"""Run only the legacy cleanup fragment with a disposable filesystem and no elevation."""
import os
import re
from pathlib import Path
import subprocess
import tempfile
import textwrap

source = (Path(__file__).resolve().parents[1] / "Sources/DaikinAir/AwakeManager.swift").read_text()
match = re.search(r'let removeScript = """\n(.*?)\n\s*"""', source, re.S)
assert match, "Could not locate cleanup script in AwakeManager.swift"
fragment = textwrap.dedent(match.group(1))
assert os.geteuid() != 0
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    old = root / "local/libexec/skylight-pmset"
    rule = root / "sudoers.d/skylight-pmset"
    priv = root / "PrivilegedHelperTools/local.daikin.air.ha-menu.pmset"
    for item in (old, rule, priv):
        item.parent.mkdir(parents=True)
        item.parent.chmod(0o755)
    (root / "local").chmod(0o755)
    other = rule.with_name("unrelated")
    other.write_text("preserve")
    fragment = (fragment
                .replace("/usr/local", "./local")
                .replace("/private/etc", ".")
                .replace("/Library/PrivilegedHelperTools", "./PrivilegedHelperTools"))
    fragment = fragment.replace('stat -f %u ./sudoers.d)" = 0 ]', f'stat -f %u ./sudoers.d)" = {os.geteuid()} ]')
    fragment = fragment.replace('stat -f %u ./PrivilegedHelperTools)" = 0 ]', f'stat -f %u ./PrivilegedHelperTools)" = {os.geteuid()} ]')
    assert "/usr/local" not in fragment and "/etc" not in fragment and "/Library" not in fragment
    assert sorted(line.strip() for line in fragment.splitlines() if "rm " in line) == [
        "/bin/rm -f ./PrivilegedHelperTools/local.daikin.air.ha-menu.pmset",
        "/bin/rm -f ./sudoers.d/skylight-pmset ./local/libexec/skylight-pmset"]
    def clean():
        return subprocess.run(["/bin/sh", "-eu", "-c", fragment], cwd=tmp).returncode
    for mask in range(8):
        if mask & 1:
            old.touch()
        if mask & 2:
            rule.touch()
        if mask & 4:
            priv.touch()
        assert clean() == 0 and not old.exists() and not rule.exists() and not priv.exists()
    # Homebrew-style 0775 /usr/local should succeed
    (root / "local").chmod(0o775)
    old.touch()
    rule.touch()
    priv.touch()
    assert clean() == 0 and not old.exists() and not rule.exists() and not priv.exists()
    (root / "local").chmod(0o755)
    # Group-writable sudoers.d must be rejected
    rule.parent.chmod(0o775)
    old.touch()
    rule.touch()
    assert clean() != 0 and old.exists() and rule.exists()
    rule.parent.chmod(0o755)
    # World-writable /usr/local/libexec must be rejected
    old.parent.chmod(0o777)
    assert clean() != 0 and old.exists() and rule.exists()
    old.parent.chmod(0o755)
    # Symlinked /usr/local/libexec must be rejected
    old.parent.rename(root / "moved")
    old.parent.symlink_to(root / "moved")
    assert clean() != 0 and old.exists() and rule.exists()
    assert other.read_text() == "preserve"
    print("PASS: disposable helper/rule cleanup (legacy + PrivilegedHelperTools), Homebrew 0775 /usr/local, strict sudoers.d, world-writable and symlink rejection")
