"""Smoke tests on a loopback emulator or an explicitly authorised phone model."""
import argparse
import json
import re
import subprocess
import time

BUNDLE = "org.hanzimate.reader"
parser = argparse.ArgumentParser()
parser.add_argument("target", help="HDC loopback target, e.g. 127.0.0.1:15567")
parser.add_argument("--explain", action="store_true", help="wait for real on-device generation on the owned sample")
parser.add_argument("--cancel-explanation", action="store_true", help="interrupt real generation with original playback then explain a different sample")
parser.add_argument("--ocr", action="store_true", help="hit two rows in the real two-column sample image")
parser.add_argument("--mate-ocr-only", metavar="EXPECTED_MODEL", help="physical Mate: only read the bundled public notice, never the gallery or wordbook")
parser.add_argument("--physical-phone", metavar="EXPECTED_MODEL", help="authorised phone: public samples, saved sample word and optional OCR, meaning, sound or generation checks")
parser.add_argument("--no-ocr", action="store_true", help="on an unsupported emulator check the explanation, public photo and exit; never counts as successful OCR")
parser.add_argument("--source-word", action="store_true", help="save a word outside the built-in lessons")
parser.add_argument("--selected-meaning", action="store_true", help="hear a selected source term without requesting a full model explanation")
parser.add_argument("--sound", action="store_true", help="check the real system voice listing and preview callback")
parser.add_argument("--family-names", action="store_true", help="enter two fictitious names, check spelling, restart and browse")
parser.add_argument("--browse-family-fixtures", action="store_true", help="browse the saved synthetic pair without opening a keyboard")
parser.add_argument("--manage-book", action="store_true", help="on the saved synthetic pair, cancel edits/deletion and check saved lesson playback")
parser.add_argument("--remove-test-word", action="store_true", help="on a test book with no other words due, add a fresh public word, practice, delete and check after restart")
parser.add_argument("--deny-microphone", action="store_true", help="on the test emulator only, decline an ungranted microphone and browse")
parser.add_argument("--paged-browse", action="store_true", help="with the saved family pair and sample word, test returning to a later group")
parser.add_argument("--answer-first-review", action="store_true", help="on a fresh test book, answer the saved word's first listening question")
parser.add_argument("--physical-review-outcomes", action="store_true", help="on the authorised phone, check retry, reveal and skip with the public sample word")
parser.add_argument("--physical-missing-question", action="store_true", help="on the authorised phone, keep an unchecked source word out of multiple-choice review")
parser.add_argument("--physical-paged-browse", action="store_true", help="on the authorised phone, add disposable entries, check grouped browsing and remove them")
parser.add_argument("--cleanup-paged-fixtures", metavar="SUFFIX", help="remove disposable grouped-browse entries after an interrupted authorised-phone check")
parser.add_argument("--review-intervals", action="store_true", help="on the known synthetic test book only, check review outcomes and restart")
parser.add_argument("--notice-practice", action="store_true", help="recognize a saved word in a different authored notice, leave before answering and hear the answer on request")
args = parser.parse_args()
if args.ocr and args.no_ocr:
    parser.error("Select either the real OCR path or the unsupported-device path.")
if args.mate_ocr_only and any(v for k, v in vars(args).items() if k not in ("target","mate_ocr_only")):
    parser.error("Do not combine the physical phone check with emulator scenarios.")
if args.physical_phone:
    allowed = {"target", "physical_phone", "ocr", "selected_meaning", "sound", "explain", "answer_first_review", "physical_review_outcomes", "physical_missing_question", "physical_paged_browse", "cleanup_paged_fixtures"}
    if any(v for k, v in vars(args).items() if k not in allowed):
        parser.error("Physical phone mode permits only public sample, sound, generation and review checks.")
if not args.mate_ocr_only and not args.physical_phone and not re.fullmatch(r"127\.0\.0\.1:\d+", args.target):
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
                    if any(label.fullmatch(node.get(key, "")) for key in
                           ("text", "description", "originalText", "id")):
                        return node
                elif label in (node.get("text"), node.get("description"), node.get("originalText"), node.get("id")):
                    return node
        time.sleep(.2)
    raise AssertionError("not found in app: " + str(label))


def center(label):
    x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", find(label)["bounds"]))
    return str((x1+x2)//2), str((y1+y2)//2)


def tap(label):
    shell("uitest", "uiInput", "click", *center(label))


def tap_after_scroll(label):
    for _ in range(4):
        try:
            tap(label)
            return
        except AssertionError:
            shell("uitest", "uiInput", "swipe", "630", "2300", "630", "900", "300")
            time.sleep(.3)
    tap(label)


def find_after_scroll(label):
    for _ in range(5):
        try:
            return find(label)
        except AssertionError:
            shell("uitest", "uiInput", "swipe", "630", "2300", "630", "900", "300")
            time.sleep(.3)
    return find(label)


def tap_picker_word(word):
    for _ in range(8):
        try:
            tap(word)
            return
        except AssertionError:
            pass
        try:
            tap("下一组")
        except AssertionError:
            break
    raise AssertionError("word not found in picker: " + word)


def show_sample(title):
    for _ in range(8):
        try:
            find("试读：" + title)
            return
        except AssertionError:
            tap_after_scroll("换份示例")
    raise AssertionError("sample not found: " + title)


def go_home():
    for _ in range(6):
        try:
            find("读生活文字")
            return
        except AssertionError:
            pass
        try:
            tap("首页")
        except AssertionError:
            shell("uitest", "uiInput", "keyEvent", "Back")
        time.sleep(.3)
    raise AssertionError("could not return to the home page")


if args.mate_ocr_only:
    if (shell("param","get","const.product.devicetype").strip() != "phone"
        or shell("param","get","const.product.model").strip() != args.mate_ocr_only
        or not re.search(r"\bMate\b", shell("param","get","const.product.name"), re.I)):
        parser.error("Selected target does not match the authorised Mate phone.")
elif args.physical_phone:
    if (shell("param", "get", "const.product.devicetype").strip() != "phone"
        or shell("param", "get", "const.product.model").strip() != args.physical_phone):
        parser.error("Selected target does not match the authorised phone model.")
else:
    assert "emulator" in shell("param", "get", "const.product.model").lower()
shell("aa", "start", "-b", BUNDLE, "-a", "EntryAbility")
go_home()
if args.deny_microphone:
    perm = shell("atm", "dump", "-t", "-b", BUNDLE)
    assert re.search(r'"permissionName"\s*:\s*"ohos.permission.MICROPHONE"\s*,\s*"grantStatus"\s*:\s*-1', perm), "refusing to change an existing microphone grant"
    tap("字词本")
    tap("语音查找")
    path = "/data/local/tmp/hanzi-mate-microphone-dialog.json"
    for _ in range(5):
        shell("uitest", "dumpLayout", "-p", path)
        dialog = list(nodes(json.loads(shell("cat", path))))
        labels = " ".join(n.get("text", "") for n in dialog)
        if "没有开启麦克风。" in labels:
            break
        if "识伴" in labels and "麦克风" in labels:
            deny = next((n for n in dialog if n.get("text") in ("不允许","拒绝","禁止")), None)
            if deny:
                a,b,c,d = map(int, re.findall(r"-?\d+", deny["bounds"]))
                shell("uitest", "uiInput", "click", str((a+c)//2), str((b+d)//2))
                break
        time.sleep(.4)
    find("没有开启麦克风。可以直接浏览本里的字词。")
    tap("浏览字词")
    find("听这一组")
    tap("首页")
    print("PASS: declined microphone, kept the book and reached browse without typing", flush=True)
pair = [("温宁", "楼上邻居"), ("温凝", "合唱队友")]
if args.family_names:
    tap("字词本")
    for name, note in pair:
        tap("添加字词或姓名")
        shell("uitest", "uiInput", "inputText", *center("bookWord"), name)
        shell("uitest", "uiInput", "inputText", *center("bookNote"), note)
        tap("核对写法")
        find(name)
        find(note)
        tap("返回修改")
        find("bookWord")
        tap("核对写法")
        tap("确认保存")
        try:
            find("已保存：" + name)
        except AssertionError:
            find("这条已经在本里了。")
            tap("返回修改")
            tap("取消")
if args.family_names or args.browse_family_fixtures:
    shell("aa", "force-stop", BUNDLE)
    shell("aa", "start", "-b", BUNDLE, "-a", "EntryAbility")
    tap("字词本")
    tap("浏览字词")
    for name, note in pair:
        while True:
            try:
                tap(note)
                break
            except AssertionError:
                assert find("下一组")["enabled"] == "true", "name missing after restart"
                tap("下一组")
        find(name + "，" + note)
        shell("uitest", "uiInput", "keyEvent", "Back")
        find(note)
    tap("首页")
    find("读生活文字")
    print("PASS: two spellings and notes survived restart; each detail returns to its own group", flush=True)
if args.manage_book:
    tap("字词本")
    tap("浏览字词")
    tap("楼上邻居")
    find("温宁，楼上邻居")
    tap("修改写法或备注")
    assert find("bookWord")["text"] == "温宁"
    assert find("bookNote")["text"] == "楼上邻居"
    tap("核对写法")
    tap("返回修改")
    tap("取消")
    find("温宁，楼上邻居")
    tap("删除这条")
    find("要删除温宁，楼上邻居吗？这条的练习记录也会删除。")
    shell("uitest","uiInput","keyEvent","Back")
    find("保留这条。")
    tap("返回")
    find("楼上邻居")
    tap("首页")
if args.sound:
    tap("朗读声音")
    def voice_buttons():
        path = "/data/local/tmp/hanzi-mate-sound-layout.json"
        shell("uitest", "dumpLayout", "-b", BUNDLE, "-p", path)
        tree = json.loads(shell("cat", path))
        choices = []
        def text_below(node):
            values = [node["attributes"].get("text", "")]
            for child in node.get("children", []):
                values.extend(text_below(child))
            return [value for value in values if value]
        def collect(node):
            if node["attributes"].get("type") == "Button":
                values = text_below(node)
                label = next((value for value in values if re.fullmatch(r"普通话.+声|声音 \d+", value)), None)
                if label:
                    choices.append((node["attributes"], label, any("当前使用" in value for value in values)))
            for child in node.get("children", []):
                collect(child)
        collect(tree)
        return choices
    def voice_button(label=None, current=None):
        for _ in range(15):
            for node, name, is_current in voice_buttons():
                if (label is None or name == label) and (current is None or current == is_current):
                    return node, name
            time.sleep(.3)
        raise AssertionError("voice choice not found")
    def preview(node, expected):
        x1, y1, x2, y2 = map(int, re.findall(r"-?\d+", node["bounds"]))
        shell("uitest", "uiInput", "click", str((x1+x2)//2), str((y1+y2)//2))
        deadline = time.monotonic() + 18
        while True:
            try:
                find(expected)
                return
            except AssertionError:
                if time.monotonic() >= deadline:
                    raise
    try:
        choice, original = voice_button(current=True)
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
        preview(choice, "这是当前使用的声音。")
        print("Sound: " + original + ", playback complete; single voice: " + str(single), flush=True)
        if not single:
            other_choice, other = voice_button(current=False)
            preview(other_choice, "用这个声音")
            tap("用这个声音")
            voice_button(label=other, current=True)
            shell("aa", "force-stop", BUNDLE)
            shell("aa", "start", "-b", BUNDLE, "-a", "EntryAbility")
            tap("朗读声音")
            voice_button(label=other, current=True)
            original_choice, _ = voice_button(label=original, current=False)
            preview(original_choice, "用这个声音")
            tap("用这个声音")
            voice_button(label=original, current=True)
            print("Sound: a second voice persisted across restart; original restored", flush=True)
    tap("首页")
tap("读生活文字")
if args.no_ocr:
    find(re.compile(".*这台设备不能识别照片里的字。可以试读示例文字，或者回首页。"))
    tap("听操作说明")
    for label in ("拍照读文字","从图库读文字"):
        try:
            find(label)
        except AssertionError:
            continue
        raise AssertionError("unsupported photo input offered: " + label)
tap("试读示例文字")
if args.no_ocr:
    tap("在示例照片上选字")
    find("noticePhoto")
    find(re.compile(".*这是示例照片。这台设备不能识别照片里的字。"))
    assert find("读几行")["enabled"] in (False,"false")
    assert find("重听")["enabled"] in (False,"false")
    tap("首页")
    find("读生活文字")
    print("PASS: unsupported capability explained; sample photo yields no selectable text and returns home", flush=True)
    tap("读生活文字")
    tap("试读示例文字")
if args.ocr or args.mate_ocr_only:
    tap("在示例照片上选字")
    def photo_tap(px,py):
        a,b,c,d = map(int,re.findall(r"-?\d+",find("noticePhoto")["bounds"]))
        scale = min((c-a)/1200,(d-b)/640)
        shell("uitest","uiInput","click",str(round((a+c)/2+(px-600)*scale)),str(round((b+d)/2+(py-320)*scale)))
    photo_tap(280,288)
    single = find_after_scroll("selectedOriginal")["text"]
    assert "钥匙" in single and "认领" not in single
    tap_after_scroll("听解释或学词")
    find("选中的原文")
    find(single)
    tap("返回")
    assert find_after_scroll("selectedOriginal")["text"] == single
    for _ in range(4):
        shell("uitest", "uiInput", "swipe", "630", "900", "630", "2300", "300")
        time.sleep(.2)
    tap("读几行")
    photo_tap(280,370)
    original = find_after_scroll("selectedOriginal")["text"]
    assert "钥匙" in original and "认领" in original and "周六" not in original, original
    assert original.index("钥匙") < original.index("认领"), original
    print("Sample OCR:", original, flush=True)
    tap("首页")
    if args.mate_ocr_only:
        find("读生活文字")
        print("PASS: real OCR single line and same-column range, no gallery or wordbook access", flush=True)
        raise SystemExit(0)
    tap("读生活文字")
    tap("试读示例文字")
def generation():
    tap("听解释")
    deadline = time.monotonic() + 100
    while time.monotonic() < deadline:
        try:
            observed = find("explanationResult")["text"]
        except AssertionError:
            observed = ''
        if observed:
            print("Sample response:", observed, flush=True)
            return observed
        for failure in ("这次没能解释整段", "这次等待时间较长", "上一段还没处理完"):
            try:
                message = find(re.compile(re.escape(failure) + r".*"))["text"]
                print("Sample response:", message, flush=True)
                return message
            except AssertionError:
                pass
        time.sleep(.5)
    else:
        raise AssertionError("timed out waiting for local model")
if args.selected_meaning:
    tap_after_scroll("换份示例")
    tap("从原文选词")
    tap("施工")
    tap("听这个词的意思")
    find_after_scroll("施工，正在干工程活。")
    tap_after_scroll("返回原文")
    find("东门施工，行人请从西门绕行。")
    show_sample("失物招领")
    print("PASS: selected exactly 施工, requested its authored meaning, returned to the same sample without requesting whole-sample generation", flush=True)
if args.cancel_explanation:
    tap("听解释")
    find(re.compile("正在解释。想先听原文.*"))
    tap("听原文")
    tap("换份示例")
    after = generation()
    assert not after.startswith(("这次没能解释整段", "这次等待时间较长", "上一段还没处理完")), \
        "replacement request did not return a final answer"
    print("PASS: after interrupting the first request, the new request returned an answer", flush=True)
    show_sample("失物招领")
if args.explain:
    first = generation()
    tap_after_scroll("换份示例")
    second = generation()
    assert all(not s.startswith(("这次没能解释整段", "这次等待时间较长", "上一段还没处理完")) for s in (first, second)), "a sample did not receive a generated explanation"
    show_sample("失物招领")
word = "钥匙" if args.source_word or args.physical_missing_question else "认领"
tap("从原文选词")
tap_picker_word(word)
shell("uitest", "uiInput", "swipe", "630", "2400", "630", "1700", "300")
time.sleep(.3)
tap("加入字词本")
find(re.compile(r"(?:已保存：|已加入复习：)" + re.escape(word) + r"|这个词已经在字词本里了。"))
shell("aa", "force-stop", BUNDLE)
shell("aa", "start", "-b", BUNDLE, "-a", "EntryAbility")
tap("字词本")
tap("浏览字词")
tap(word)
find(word)
if args.manage_book and not args.source_word:
    tap("听词义和例句")
    find("认领。把自己丢的东西领回来。比如：有人捡到一把雨伞，请失主到服务台认领。")
    print("PASS: cancelled correction, backed out of deletion, reopened a saved lesson and requested its meaning", flush=True)
tap("首页")
tap("练一练")
if args.physical_missing_question:
    try:
        find("确认选择")
    except AssertionError:
        tap("现在再练")
        find("确认选择")
    tap_after_scroll("跳过")
    find("有些词还没有合适的复习题。可以到字词本听读。")
    tap("去字词本听读")
    tap("浏览字词")
    tap(word)
    tap("删除这条")
    find("要删除" + word + "吗？这条的练习记录也会删除。")
    tap("确认删除")
    find("已删除。")
else:
    try:
        find("确认选择")
    except AssertionError:
        tap("现在再练")
        find("确认选择")
if args.answer_first_review:
    find("听音选字")
    tap(re.compile(r"[123]\s+" + re.escape(word)))
    tap("确认选择")
    find(re.compile("选对了。" + re.escape(word) + "。.*"))
    print("PASS: answered listening question for " + word, flush=True)
if args.physical_review_outcomes:
    find("听音选字")
    wrong = find(re.compile(r"[123]\s+(?!" + re.escape(word) + r"$).+"))["text"]
    tap(wrong)
    tap("确认选择")
    find("这次没有选中。可以再试一次，也可以听答案。")
    tap("再试一次")
    tap(re.compile(r"[123]\s+" + re.escape(word)))
    tap("确认选择")
    find(re.compile("选对了。" + re.escape(word) + "。.*"))
    tap_after_scroll("继续复习")
    find("这次能练的词已经练完了。")
    tap("首页")

    tap("练一练")
    try:
        find("确认选择")
    except AssertionError:
        tap("现在再练")
    tap_after_scroll("听答案")
    find(re.compile("这个词是" + re.escape(word) + "。.*"))
    tap_after_scroll("继续复习")
    find("这次能练的词已经练完了。")
    tap("首页")

    tap("练一练")
    try:
        find("确认选择")
    except AssertionError:
        tap("现在再练")
    tap_after_scroll("跳过")
    find("这次能练的词已经练完了。")
    print("PASS: wrong answer, retry, reveal and skip all completed on the authorised phone", flush=True)
tap("首页")
find("读生活文字")
if args.physical_missing_question:
    print("PASS: unchecked source word stayed in the book without a manufactured question and was removed after the check", flush=True)
print("PASS: save sample word, restart ability/process, find and hear word request, enter and exit review")
if args.notice_practice:
    tap("读生活文字")
    tap("试读示例文字")
    show_sample("值班室告示")
    other = "失物架上有一副眼镜，请到值班室认领。"
    find(other)
    find("这份示例里有字词本里的词。可以先听原文。需要时也能听解释、从原文选词，或认读其中学过的词。")
    tap("认读学过的词")
    find("在示例里认词")
    find("看字选音")
    assert find("确认选择")["enabled"] in (False, "false")
    tap(re.compile(r"1\s+试听"))
    tap("返回原文")
    find(other)
    tap("听原文")
    tap("认读学过的词")
    for index in range(1, 4):
        tap(re.compile(str(index) + r"\s+试听"))
        tap("确认选择")
        try:
            find("选对了。认领。把自己丢的东西领回来。")
            break
        except AssertionError:
            tap("再试一次")
    else:
        raise AssertionError("none of the three pronunciations matched the saved word")
    tap("返回原文")
    tap("认读学过的词")
    tap("听答案")
    find("这个词是认领。把自己丢的东西领回来。")
    tap("返回原文")
    find(other)
    tap("首页")
    find("读生活文字")
    print("PASS: same saved word in a different sample, optional audio choices, exit to exact notice, original playback and explicit answer", flush=True)
if args.remove_test_word:
    term = "小区"
    def save_fresh():
        tap("读生活文字")
        tap("试读示例文字")
        tap("从原文选词")
        tap(term)
        tap("加入字词本")
        # Only this exact success authorizes deleting our newly created test entry.
        find("已保存：" + term)
        tap("返回原文")
        tap("首页")
    def remove_fresh():
        tap("字词本")
        tap("浏览字词")
        for _ in range(16):
            try:
                tap(term)
                break
            except AssertionError:
                assert find("下一组")["enabled"] in ("true",True)
                tap("下一组")
        else:
            raise AssertionError("new test entry not found")
        tap("删除这条")
        find("要删除" + term + "吗？这条的练习记录也会删除。")
        tap("确认删除")
        find("已删除。")
        tap("首页")
    for attempt in range(2):
        save_fresh()
        tap("练一练")
        find("听音选字")
        choice = re.compile(r"[123]\s+" + term)
        find(choice)
        if attempt == 0:
            tap(choice)
            tap("确认选择")
            find(re.compile("选对了。" + term + "。.*"))
        tap("首页")
        remove_fresh()
        shell("aa","force-stop",BUNDLE)
        shell("aa","start","-b",BUNDLE,"-a","EntryAbility")
        tap("练一练")
        find("今天没有到时间要复习的词。想练的话，也可以现在练。")
        tap("首页")
    print("PASS: newly added test word answered, removed, absent from due queue, re-added with a fresh first question and removed again", flush=True)
if args.review_intervals:
    tap("练一练")
    known = {"认领": {"领取","认领","招领"}, "绕行": {"通行","绕行","行人"},
             "钥匙": {"钥匙","出口","服务台"}}
    def choices():
        return [find(re.compile(str(i) + r"\s+.+"))["text"] for i in range(1,4)]
    touched = []
    for _ in range(len(known) + 1):
        try:
            find("确认选择")
        except AssertionError:
            find("现在再练")
            break
        labels = choices()
        visible = {s.split(maxsplit=1)[1] for s in labels}
        if visible == {"试听"}:
            term = find(re.compile("|".join(known)))["text"]
            tap("跳过")
            action = "skip"
        else:
            find("听音选字")
            term = next((k for k in known if known[k] == visible), None)
            assert term, "refusing to change an unfamiliar test word"
            if "retry" not in touched:
                wrong = next(s for s in labels if s.split(maxsplit=1)[1] != term)
                # Selecting without confirming, then leaving, keeps this same question due.
                tap(wrong)
                tap("首页")
                tap("练一练")
                assert {s.split(maxsplit=1)[1] for s in choices()} == known[term]
                tap(re.compile(r"[123]\s+" + re.escape(wrong.split(maxsplit=1)[1])))
                tap("确认选择")
                find("再试一次")
                tap("再试一次")
                tap(re.compile(r"[123]\s+" + re.escape(term)))
                tap("确认选择")
                find(re.compile("选对了。" + re.escape(term) + "。.*"))
                tap("继续复习")
                action = "retry"
            elif "reveal" not in touched:
                tap("听答案")
                find(re.compile("这个词是" + re.escape(term) + "。.*"))
                tap("继续复习")
                action = "reveal"
            else:
                tap("跳过")
                action = "skip"
        touched.append(action)
    else:
        raise AssertionError("the due queue did not finish")
    shell("aa","force-stop",BUNDLE)
    shell("aa","start","-b",BUNDLE,"-a","EntryAbility")
    tap("练一练")
    find("今天没有到时间要复习的词。想练的话，也可以现在练。")
    tap("现在再练")
    find("确认选择")
    tap("首页")
    find("读生活文字")
    print("PASS: observed actions", touched, "; after restart none due, voluntary practice can open and exit", flush=True)
if args.paged_browse:
    tap("读生活文字")
    tap("试读示例文字")
    for term in ("认领", "绕行"):
        if term == "绕行":
            show_sample("道路施工")
        tap("从原文选词")
        tap_picker_word(term)
        tap_after_scroll("加入字词本")
        try:
            find("已保存：" + term)
        except AssertionError:
            find("这个词已经在字词本里了。")
        tap_after_scroll("返回原文")
    tap("首页")
    tap("字词本")
    tap("浏览字词")
    tap("下一组")
    tap("绕行")
    find("再听一次")
    tap("返回")
    find("绕行")
    assert find("上一组")["enabled"] in (True, "true")
    tap("上一组")
    find("温宁")
    tap("首页")
    print("PASS: opened a word from the second group and returned to the same group", flush=True)
if args.physical_paged_browse or args.cleanup_paged_fixtures:
    suffix = args.cleanup_paged_fixtures or str(int(time.time()))[-6:]
    created = ["临时甲" + suffix, "临时乙" + suffix, "临时丙" + suffix, "临时丁" + suffix]

    def remove_created(term):
        go_home()
        tap("字词本")
        tap("浏览字词")
        for _ in range(32):
            try:
                tap_after_scroll(term)
                break
            except AssertionError:
                next_group = find_after_scroll("下一组")
                assert next_group["enabled"] in (True, "true"), "temporary entry missing during cleanup: " + term
                tap_after_scroll("下一组")
        else:
            raise AssertionError("temporary entry missing during cleanup: " + term)
        tap("管理这条")
        tap("删除这条")
        find("要删除" + term + "吗？删除后不能恢复。")
        tap("确认删除")
        find("已删除。")

    saved = created.copy() if args.cleanup_paged_fixtures else []
    try:
        if args.physical_paged_browse:
            go_home()
            tap("字词本")
            for term in created:
                tap("添加字词或姓名")
                shell("uitest", "uiInput", "inputText", *center("bookWord"), term)
                tap("核对写法")
                find(term)
                tap("确认保存")
                find("已保存：" + term)
                saved.append(term)
            tap("浏览字词")
            first = find(re.compile(r"第 1 组，共 \d+ 组"))["text"]
            groups = int(re.search(r"共 (\d+) 组", first).group(1))
            assert groups >= 2
            for group in range(2, groups + 1):
                tap_after_scroll("下一组")
                find("第 " + str(group) + " 组，共 " + str(groups) + " 组")
            tap_after_scroll(created[-1])
            find("再听一次")
            tap("返回")
            find_after_scroll(created[-1])
            assert find_after_scroll("上一组")["enabled"] in (True, "true")
            print("PASS: grouped wordbook showed position, opened the last group and returned to it", flush=True)
    finally:
        for term in reversed(saved):
            remove_created(term)
        go_home()
        find("读生活文字")
