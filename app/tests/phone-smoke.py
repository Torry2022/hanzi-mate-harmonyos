"""Walk the real ArkUI screens. Only targets an explicitly named local phone emulator."""
import argparse
import json
import re
import subprocess
import time

BUNDLE = "org.hanzimate.reader"
parser = argparse.ArgumentParser()
parser.add_argument("target", help="HDC loopback target, e.g. 127.0.0.1:15567")
parser.add_argument("--explain", action="store_true", help="wait for real on-device generation on the owned sample")
parser.add_argument("--ocr", action="store_true", help="hit two rows in the real two-column sample image")
parser.add_argument("--source-word", action="store_true", help="save a word outside the built-in lessons")
parser.add_argument("--sound", action="store_true", help="check the real system voice listing and preview callback")
parser.add_argument("--answer-first-review", action="store_true", help="on a fresh test book, answer the saved word's first listening question")
args = parser.parse_args()
if not re.fullmatch(r"127\.0\.0\.1:\d+", args.target):
    parser.error("This smoke test only runs on a loopback emulator.")


def shell(*cmd):
    return subprocess.check_output(["hdc", "-t", args.target, "shell", *cmd],
                                   encoding="utf-8", errors="replace", timeout=12)


def nodes(root):
    yield root["attributes"]
    for child in root.get("children", []):
        yield from nodes(child)


def find(label):
    path = "/data/local/tmp/hanzi-mate-layout.json"
    for _ in range(5):
        reply = shell("uitest", "dumpLayout", "-b", BUNDLE, "-p", path)
        if "saved" in reply:
            tree = json.loads(shell("cat", path))
            for node in nodes(tree):
                if isinstance(label, re.Pattern):
                    if label.fullmatch(node.get("text", "")):
                        return node
                elif label in (node.get("text"), node.get("description"), node.get("originalText"), node.get("id")):
                    return node
        time.sleep(.2)
    raise AssertionError("not found in app: " + str(label))


def tap(label):
    x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", find(label)["bounds"]))
    shell("uitest", "uiInput", "click", str((x1+x2)//2), str((y1+y2)//2))


assert "emulator" in shell("param", "get", "const.product.model").lower()
shell("aa", "start", "-b", BUNDLE, "-a", "EntryAbility")
if args.sound:
    tap("朗读声音")
    def preview(label, expected):
        tap(label)
        deadline = time.monotonic() + 18
        while True:
            try:
                find(expected)
                return
            except AssertionError:
                if time.monotonic() >= deadline:
                    raise
    try:
        choice = find(re.compile(r"试听：.*（当前）"))
    except AssertionError:
        find("暂时查不到本机的朗读声音。原来的设置没有变。")
        print("Sound: offline voice catalogue unavailable; preview not verified", flush=True)
    else:
        single = False
        try:
            find("这台设备目前只有一种普通话声音，可以试听。")
            single = True
        except AssertionError:
            find("点一个声音试听，听完再决定是否使用。")
        original = choice["text"].removesuffix("（当前）")
        preview(choice["text"], "这是当前使用的声音。")
        print("Sound: " + choice["text"] + ", playback complete; single voice: " + str(single), flush=True)
        if not single:
            other = find(re.compile(r"试听：(?!.*（当前）).+"))["text"]
            preview(other, "用这个声音")
            tap("用这个声音")
            find(other + "（当前）")
            shell("aa", "force-stop", BUNDLE)
            shell("aa", "start", "-b", BUNDLE, "-a", "EntryAbility")
            tap("朗读声音")
            find(other + "（当前）")
            preview(original, "用这个声音")
            tap("用这个声音")
            find(original + "（当前）")
            print("Sound: a second voice persisted across restart; original restored", flush=True)
    tap("回首页")
tap("读生活文字")
tap("试读一张告示")
if args.ocr:
    tap("在告示照片上选字")
    def photo_tap(px,py):
        a,b,c,d = map(int,re.findall(r"-?\d+",find("noticePhoto")["bounds"]))
        scale = min((c-a)/1200,(d-b)/640)
        shell("uitest","uiInput","click",str(round((a+c)/2+(px-600)*scale)),str(round((b+d)/2+(py-320)*scale)))
    photo_tap(280,288)
    assert "钥匙" in find("selectedOriginal")["text"]
    tap("读几行")
    photo_tap(280,370)
    original = find("selectedOriginal")["text"]
    assert "钥匙" in original and "认领" in original and "周六" not in original, original
    print("Sample OCR:", original, flush=True)
    tap("返回首页")
    tap("读生活文字")
    tap("试读一张告示")
def generation():
    tap("听解释")
    deadline = time.monotonic() + 100
    path = "/data/local/tmp/hanzi-mate-layout.json"
    while time.monotonic() < deadline:
        shell("uitest", "dumpLayout", "-b", BUNDLE, "-p", path)
        labels = [node.get("text","") for node in nodes(json.loads(shell("cat", path)))]
        observed = next((s for s in labels if s.startswith(("这段话的意思是：","这次没能解释整段","这次等待时间较长","上一段还没处理完"))), "")
        if observed:
            print("Sample response:", observed, flush=True)
            return observed
        time.sleep(.5)
    else:
        raise AssertionError("timed out waiting for local model")
if args.explain:
    first = generation()
    tap("换份示例")
    second = generation()
    assert all(s.startswith("这段话的意思是：") for s in (first, second)), "a sample did not receive a generated explanation"
    tap("换份示例")
word = "钥匙" if args.source_word else "认领"
if args.source_word:
    tap("从原文选词")
    tap(word)
else:
    tap("学词：" + word)
tap("加入字词本")
try:
    find("已保存：" + word)
except AssertionError:
    find("这个词已经在字词本里了。")
shell("aa", "force-stop", BUNDLE)
shell("aa", "start", "-b", BUNDLE, "-a", "EntryAbility")
tap("我的字词本")
tap("浏览字词")
tap("听：" + word)
find(word)
tap("回首页")
tap("复习字词")
find("确认选择")
if args.answer_first_review:
    find("听音选字")
    tap(re.compile(r"[123]\s+" + re.escape(word)))
    tap("确认选择")
    find(re.compile("选对了。" + re.escape(word) + "。.*"))
    print("PASS: answered listening question for " + word, flush=True)
tap("回首页")
find("读生活文字")
print("PASS: save sample word, restart ability/process, find and hear word request, enter and exit review")
