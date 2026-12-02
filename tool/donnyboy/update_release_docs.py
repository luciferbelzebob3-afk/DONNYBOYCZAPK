import json, os, re, subprocess
from pathlib import Path
repo = os.environ["GITHUB_REPOSITORY"]
release = json.loads(subprocess.check_output(["gh","api",f"repos/{repo}/releases/latest"]))
tag = release["tag_name"]
assert re.fullmatch(r"v\d+\.\d+\.\d+", tag)
version = tag[1:]
asset = next(a for a in release["assets"] if a["name"] == f"DonnyBoy-{version}.apk" and a["size"] > 0)
subprocess.run(["curl","-fsIL",asset["browser_download_url"]],check=True,stdout=subprocess.DEVNULL)
notes = re.sub(r"^# .*?\n+", "", release.get("body") or "", count=1)
block = f'<!-- android-release:start -->\n## Aktuální vydání: {version}\n\n[**Stáhnout APK {version}**]({asset["browser_download_url"]}) · [Všechna vydání](https://github.com/{repo}/releases)\n\n{notes.strip()}\n<!-- android-release:end -->'
p = Path("README.md")
s = p.read_text()
if "<!-- android-release:start -->" in s:
    s = re.sub(r"<!-- android-release:start -->.*?<!-- android-release:end -->", lambda _: block, s, flags=re.S)
else:
    s = s.replace("## Co v aplikaci najdeš", block+"\n\n## Co v aplikaci najdeš",1)
p.write_text(s)
