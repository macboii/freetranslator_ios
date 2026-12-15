#!/usr/bin/env python3
"""Source of truth for UI strings (ko, en). Run to regenerate App/Resources/Localizable.xcstrings."""
import json, pathlib

S = {
 "tab.translate": ("번역", "Translate"),
 "tab.history": ("기록", "History"),
 "tab.vocabulary": ("단어장", "Vocabulary"),
 "tab.settings": ("설정", "Settings"),
 "action.done": ("완료", "Done"),
 "action.swap": ("언어 맞바꾸기", "Swap languages"),
 "action.paste": ("붙여넣기", "Paste"),
 "action.clear": ("지우기", "Clear"),
 "action.speak": ("읽어주기", "Read aloud"),
 "action.copy": ("복사", "Copy"),
 "action.share": ("공유", "Share"),
 "action.expand": ("크게 보기", "Show large"),
 "action.download": ("받기", "Download"),
 "action.retry": ("다시 시도", "Try again"),
 "action.close": ("닫기", "Close"),
 "action.cancel": ("취소", "Cancel"),
 "action.delete": ("삭제", "Delete"),
 "action.favorite": ("즐겨찾기", "Favorite"),
 "action.unfavorite": ("즐겨찾기 해제", "Unfavorite"),
 "action.more": ("더 보기", "More"),
 "language.auto": ("자동 감지", "Detect language"),
 "language.detected %@": ("%@ (감지됨)", "%@ (detected)"),
 "translate.input.placeholder": ("번역할 내용을 입력하세요", "Enter text"),
 "translate.copied": ("복사했어요", "Copied"),
 "translate.downloading": ("언어를 받고 있어요…", "Downloading language…"),
 "translate.unsupported": ("이 언어 조합은 아직 번역할 수 없어요", "This language pair isn't supported yet"),
 "translate.placeholder.result": ("번역 결과가 여기에 나타나요", "Translation appears here"),
 "translate.translating": ("번역하고 있어요", "Translating"),
 "translate.needsDownload %@": ("%@를 받아야 해요", "%@ needs to be downloaded"),
 "translate.needsDownload.detail": ("한 번만 받으면 인터넷 없이 번역할 수 있어요.", "Download once and translate without internet."),
 "translate.failed": ("번역하지 못했어요", "Couldn't translate"),
 "translate.recent": ("최근 번역", "Recent"),
 "compare.count %lld": ("비교 %lld", "Compare %lld"),
 "compare.hint": ("다른 엔진의 번역도 함께 보여줘요", "Shows translations from other engines"),
 "compare.title": ("다른 엔진 결과", "Other engines"),
 "compare.moreAfterDownload": ("언어를 더 받으면 더 많은 엔진과 비교할 수 있어요", "Download more to compare more engines"),
 "compare.failed": ("이 엔진은 번역하지 못했어요", "This engine couldn't translate"),
 "compare.use": ("이걸로 쓰기", "Use this"),
 "engine.appleHighFidelity": ("Apple 번역 · 고품질", "Apple Translate · High quality"),
 "engine.appleStandard": ("Apple 번역", "Apple Translate"),
 "engine.mlKit": ("Google 번역 (ML Kit)", "Google Translate (ML Kit)"),
 "engine.foundationModels": ("Apple Intelligence", "Apple Intelligence"),
 "engine.localModel %@": ("%@", "%@"),
 "languages.recent": ("최근", "Recent"),
 "languages.ready": ("바로 사용 가능", "Ready to use"),
 "languages.needsDownload": ("받아야 하는 언어", "Download needed"),
 "languages.all": ("모든 언어", "All languages"),
 "languages.search": ("언어 검색", "Search languages"),
 "languages.source": ("출발 언어", "Translate from"),
 "languages.target": ("도착 언어", "Translate to"),
 "languages.selected": ("선택됨", "Selected"),
 "history.empty.title": ("아직 번역 기록이 없어요", "No history yet"),
 "history.empty.detail": ("번역하면 여기에 저장돼요. 기록은 이 기기에만 있어요.", "Translations are saved here, only on this device."),
 "history.clear": ("기록 지우기", "Clear history"),
 "history.clear.confirm": ("기록을 지울까요?", "Clear history?"),
 "history.clear.detail": ("즐겨찾기는 남겨둬요.", "Favorites are kept."),
 "history.filter": ("보기", "Show"),
 "history.filter.all": ("전체", "All"),
 "history.filter.favorites": ("즐겨찾기", "Favorites"),
 "history.search": ("기록 검색", "Search history"),
 "settings.saveHistory": ("번역 기록 저장", "Save history"),
 "settings.resetEngines": ("엔진 선택 초기화", "Reset engine choices"),
 "settings.resetEngines.footer": ("비교에서 \"이걸로 쓰기\"로 고른 엔진을 처음 상태로 되돌려요.", "Forget engines you picked with \"Use this\"."),
 "settings.resetEngines.confirm": ("초기화", "Reset"),
 "settings.about": ("정보", "About"),
 "settings.display": ("화면", "Display"),
 "settings.appearance": ("화면 모드", "Appearance"),
 "settings.appearance.dark": ("다크", "Dark"),
 "settings.appearance.light": ("라이트", "Light"),
 "settings.appearance.system": ("시스템 설정 따르기", "Match system"),
 "settings.version": ("버전", "Version"),
 "settings.privacy": ("번역은 이 기기 안에서 처리돼요. 로그인이 필요 없어요.", "Translations are processed on this device. No sign-in needed."),
 "action.ok": ("확인", "OK"),
 "action.openSettings": ("설정 열기", "Open Settings"),
 "voice.title": ("음성", "Voice"),
 "voice.stop": ("멈추기", "Stop"),
 "voice.error.permission": ("설정에서 마이크와 음성 인식을 허용해 주세요", "Allow microphone and speech recognition in Settings"),
 "voice.error.unsupported": ("이 언어는 이 기기에서 음성 인식을 할 수 없어요", "Speech recognition isn't available for this language on this device"),
 "voice.error.network": ("음성 인식 언어를 처음 받을 때 인터넷 연결이 한 번 필요해요", "Connect to the internet once to download speech recognition"),
 "voice.error.audio": ("마이크를 사용할 수 없어요", "The microphone isn't available"),
 "conversation.title": ("대화", "Conversation"),
 "conversation.stop": ("멈추기", "Stop"),
 "conversation.listening": ("듣고 있어요…", "Listening…"),
 "conversation.prompt.me": ("버튼을 누르고 말하세요", "Tap the button and speak"),
 "conversation.onDevice": ("기기 안에서 인식 중", "Recognizing on device"),
 "conversation.autoSpeak": ("자동으로 읽어주기", "Read translations aloud"),
 "conversation.layout.faceToFace": ("마주보기", "Face to face"),
 "conversation.layout.sideBySide": ("나란히 보기", "Side by side"),
 "conversation.save.title": ("대화를 기록에 저장할까요?", "Save this conversation to history?"),
 "conversation.save": ("저장", "Save"),
 "conversation.discard": ("저장 안 함", "Don't save"),
 "settings.speech": ("음성", "Speech"),
 "settings.autoSpeak": ("번역 후 자동으로 읽어주기", "Read translations aloud"),
 "settings.speakSlowly": ("천천히 읽기", "Speak slowly"),
 "settings.voices": ("목소리", "Voices"),
 "settings.voices.automatic": ("자동", "Automatic"),
 "settings.voices.footer": ("★는 고품질 목소리예요. 더 많은 목소리는 iPhone 설정 > 손쉬운 사용 > 읽기 및 말하기 > 음성에서 받을 수 있어요.", "★ marks enhanced voices. Download more in Settings > Accessibility > Read & Speak > Voices."),
 "translate.needsDownload.mlKit": ("이 언어는 Google ML Kit 번역을 써요. 한 번 받으면(약 30MB, Wi-Fi) 인터넷 없이 번역돼요. 번역 내용은 기기 밖으로 나가지 않지만, Google이 사용 통계(기기 종류, 앱 버전, 언어 쌍, 오류)를 받아요.",
                                     "This language uses Google ML Kit. Download once (about 30 MB, Wi-Fi) to translate offline. Your text never leaves the device, but Google receives usage statistics (device type, app version, language pair, errors)."),
 "settings.engines": ("번역 엔진과 Google 표기", "Engines & Google attribution"),
 "settings.engines.apple": ("Apple 번역과 Apple Intelligence는 iPhone 안에서 동작해요. 번역할 글은 기기 밖으로 나가지 않아요.", "Apple Translate and Apple Intelligence run on your iPhone. Your text stays on the device."),
 "settings.engines.mlKit": ("Apple 번역에 없는 언어는 Google Translate(ML Kit 기기 내 번역)로 번역해요. 번역할 글은 기기 밖으로 나가지 않지만, ML Kit 언어를 받은 뒤에는 Google이 사용 통계를 받아요.", "Languages Apple doesn't cover are translated with Google Translate (ML Kit on-device translation). Your text stays on the device, but after you download an ML Kit language, Google receives usage statistics."),
 "settings.engines.googleLink": ("Google Cloud Translation 알아보기", "About Google Cloud Translation"),
 "onboarding.skip": ("건너뛰기", "Skip"),
 "onboarding.next": ("다음", "Next"),
 "onboarding.later": ("나중에", "Later"),
 "onboarding.start": ("시작하기", "Get started"),
 "onboarding.promise.title": ("평생 무료.\n로그인 없이.\n인터넷 없이.", "Free forever.\nNo sign-in.\nNo internet needed."),
 "onboarding.promise.detail": ("번역은 이 iPhone 안에서 처리돼요. 여러 번역 엔진의 결과를 비교해 볼 수도 있어요.", "Translations happen on this iPhone. You can even compare results from several engines."),
 "onboarding.languages.title": ("자주 쓰는 언어를 골라 주세요", "Pick your languages"),
 "onboarding.languages.detail": ("지금 받아 두면 비행기 안에서도 바로 번역할 수 있어요.", "Download now and translate right away, even on a plane."),
 "onboarding.languages.download": ("받기", "Download"),
 "onboarding.languages.preparing": ("언어를 받고 있어요…", "Downloading…"),
 "onboarding.ready.title": ("준비됐어요", "You're all set"),
 "onboarding.ready.offline": ("이제 인터넷 없이도 번역할 수 있어요.", "You can now translate without internet."),
 "onboarding.ready.later": ("언어는 번역할 때 언제든 받을 수 있어요.", "You can download languages any time you translate."),
 "languages.manage.title": ("언어 관리", "Languages"),
 "languages.manage.storage": ("받은 언어", "Downloaded"),
 "languages.manage.storage.value %lld %lld": ("%lld개 · 약 %lldMB", "%lld · about %lld MB"),
 "languages.manage.mlKit": ("받은 언어 (ML Kit)", "Downloaded (ML Kit)"),
 "languages.manage.mlKit.empty": ("아직 받은 ML Kit 언어가 없어요", "No ML Kit languages yet"),
 "languages.manage.mlKit.footer": ("밀어서 삭제할 수 있어요. 지운 언어는 번역할 때 다시 받을 수 있어요.", "Swipe to delete. You can download again any time."),
 "languages.manage.apple": ("시스템 언어 (Apple 번역)", "System languages (Apple Translate)"),
 "languages.manage.apple.empty": ("아직 받은 언어가 없어요", "No languages downloaded yet"),
 "languages.manage.apple.footer": ("Apple 번역 언어는 iOS가 관리해요. 설정 > 앱 > 번역에서 지울 수 있어요.", "iOS manages Apple Translate languages. Remove them in Settings > Apps > Translate."),
 "languages.manage.delete.confirm": ("이 언어를 지울까요?", "Delete this language?"),
 "camera.title": ("카메라", "Camera"),
 "camera.unavailable.title": ("이 기기에서는 실시간 카메라 번역을 쓸 수 없어요", "Live camera translation isn't available on this device"),
 "camera.unavailable.detail": ("대신 사진이나 스크린샷을 골라 번역할 수 있어요.", "You can still translate a photo or screenshot."),
 "camera.empty": ("글자를 비춰 보세요", "Point the camera at text"),
 "camera.photo.pick": ("사진 고르기", "Choose a photo"),
 "camera.torch": ("손전등", "Flashlight"),
 "camera.photo": ("사진에서 번역", "Translate a photo"),
 "camera.shutter": ("찍어서 번역", "Capture and translate"),
 "camera.pause": ("멈추기", "Pause"),
 "camera.resume": ("다시 시작", "Resume"),
 "camera.zoom": ("확대", "Zoom"),
 "camera.photo.title": ("사진 번역", "Photo translation"),
 "camera.photo.reading": ("글자를 읽고 있어요…", "Reading text…"),
 "camera.photo.noText": ("사진에서 글자를 찾지 못했어요", "No text found in this photo"),
 "vocabulary.empty.title": ("아직 저장한 단어가 없어요", "Nothing saved yet"),
 "vocabulary.empty.detail": ("번역 결과의 책갈피를 누르면 여기에 모여요. 문장은 나만의 표현집이 돼요.", "Tap the bookmark on a translation to save it here. Sentences become your phrasebook."),
 "vocabulary.save": ("단어장에 저장", "Save to vocabulary"),
 "vocabulary.saved": ("단어장에 저장했어요", "Saved to vocabulary"),
 "vocabulary.kind": ("종류", "Kind"),
 "vocabulary.kind.phrases": ("표현", "Phrases"),
 "vocabulary.kind.words": ("단어", "Words"),
 "vocabulary.noPhrases": ("저장한 표현이 없어요", "No phrases yet"),
 "vocabulary.noWords": ("저장한 단어가 없어요", "No words yet"),
 "vocabulary.search": ("단어장 검색", "Search vocabulary"),
 "vocabulary.review.start %lld": ("복습 시작 · %lld개", "Review · %lld"),
 "vocabulary.review.none": ("오늘 복습할 카드가 없어요", "Nothing to review today"),
 "vocabulary.folder": ("폴더", "Folder"),
 "vocabulary.folder.all": ("전체", "All"),
 "vocabulary.folder.new": ("새 폴더", "New folder"),
 "vocabulary.folder.name": ("폴더 이름 (예: 일본 여행)", "Folder name (e.g. Japan trip)"),
 "vocabulary.folder.create": ("만들기", "Create"),
 "vocabulary.folder.move": ("폴더로 옮기기", "Move to folder"),
 "vocabulary.folder.none": ("폴더 없음", "No folder"),
 "review.tapToFlip": ("탭하면 뜻이 보여요", "Tap to see the meaning"),
 "review.know": ("알아요", "I know it"),
 "review.dontKnow": ("몰라요", "Not yet"),
 "review.swipeHint": ("카드를 오른쪽으로 밀면 알아요, 왼쪽은 몰라요", "Swipe right if you know it, left if not"),
 "review.done.title": ("복습을 마쳤어요", "Review complete"),
 "review.done.score %lld %lld": ("알아요 %lld · 몰라요 %lld", "Known %lld · Not yet %lld"),
 "review.retryMissed": ("모르는 것만 다시", "Retry the ones I missed"),
 "result.edit": ("직접 고치기", "Edit translation"),
 "result.edited": ("직접 고친 문장", "Edited by you"),
 "result.revert": ("되돌리기", "Revert"),
 "refine.title": ("다듬기", "Refine"),
 "refine.polite": ("더 정중하게", "More polite"),
 "refine.casual": ("더 편하게", "More casual"),
 "refine.natural": ("더 자연스럽게", "More natural"),
 "refine.alternatives": ("다른 표현", "Other ways to say it"),
 "refine.grammar": ("문법 설명", "Explain grammar"),
 "refine.fixMine": ("내 문장 고치기", "Fix my sentence"),
 "refine.fixMine.result": ("고친 문장", "Corrected"),
 "refine.hint": ("원하는 다듬기를 골라 주세요", "Choose how to refine it"),
 "refine.use": ("이 문장으로 바꾸기", "Use this"),
 "refine.failed": ("지금은 다듬을 수 없어요. 잠시 뒤 다시 해 주세요.", "Couldn't refine right now. Try again shortly."),
 "refine.onDevice": ("기기 안의 Apple Intelligence로 처리해요", "Processed on device with Apple Intelligence"),
 "houseAd.label": ("광고", "Ad"),
 "houseAd.view": ("보기", "View"),
 "houseAd.hide": ("30일 동안 숨기기", "Hide for 30 days"),
 "settings.otherApps": ("만든 사람의 다른 앱", "More apps from the developer"),
}

import re, sys

# UI languages (user decision 2026-12-15). ko and en live in this file; the rest in i18n/<code>.json.
LANGUAGES = ["en", "ko", "ja", "zh-Hans", "zh-Hant", "pt-BR", "es", "de", "fr", "vi", "th", "id"]
I18N = pathlib.Path(__file__).resolve().parent / "i18n"
TRANSLATIONS = {}
for code in LANGUAGES[2:]:
    path = I18N / f"{code}.json"
    TRANSLATIONS[code] = json.loads(path.read_text()) if path.exists() else {"ui": {}, "infoPlist": {}}

PROBLEMS = []
SPEC = re.compile(r"%(?:lld|@|d)")

def entry(ko, en, key=None, table="ui"):
    values = {"en": en, "ko": ko}
    for code in LANGUAGES[2:]:
        value = TRANSLATIONS[code].get(table, {}).get(key)
        if value is None:
            PROBLEMS.append(f"missing {code}: {key}")
            continue
        if SPEC.findall(value) != SPEC.findall(en):
            PROBLEMS.append(f"format mismatch {code}: {key}")
            continue
        values[code] = value
    return {"extractionState": "manual", "localizations": {
        code: {"stringUnit": {"state": "translated", "value": value}} for code, value in values.items()}}

doc = {"sourceLanguage": "en", "version": "1.0",
       "strings": {k: entry(*v, key=k) for k, v in sorted(S.items())}}
root = pathlib.Path(__file__).resolve().parent.parent
(root / "App/Resources/Localizable.xcstrings").write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n")
print(f"{len(S)} strings")

# Info.plist strings (permission prompts, home screen name)
P = {
 "CFBundleDisplayName": ("Zero 번역기", "Zero Translator"),
 "NSMicrophoneUsageDescription": ("말한 내용을 번역하려고 마이크를 사용해요. 음성은 기기 안에서만 처리돼요.",
                                  "Zero Translator uses the microphone to translate what you say. Audio stays on this device."),
 "NSCameraUsageDescription": ("비추는 글자를 번역하려고 카메라를 사용해요. 영상은 기기 안에서만 처리되고 저장하지 않아요.",
                              "The camera reads text you point it at so it can be translated. Video stays on this device and is never saved."),
 "NSSpeechRecognitionUsageDescription": ("말한 내용을 글자로 바꾸려고 음성 인식을 사용해요. 기기 안에서만 처리되고 밖으로 보내지 않아요.",
                                         "Speech recognition turns what you say into text. It runs on this device and nothing is sent out."),
}
info = {"sourceLanguage": "en", "version": "1.0",
        "strings": {k: entry(*v, key=k, table="infoPlist") for k, v in sorted(P.items())}}
(root / "App/Resources/InfoPlist.xcstrings").write_text(json.dumps(info, ensure_ascii=False, indent=2) + "\n")
print(f"{len(P)} Info.plist strings")

# Keep the translators' source in sync with this file.
(I18N / "source.json").write_text(json.dumps(
    {"ui": {k: {"ko": v[0], "en": v[1]} for k, v in sorted(S.items())},
     "infoPlist": {k: {"ko": v[0], "en": v[1]} for k, v in sorted(P.items())}},
    ensure_ascii=False, indent=1) + "\n")

if PROBLEMS:
    print(f"{len(PROBLEMS)} translation problems (first 10):")
    for problem in PROBLEMS[:10]:
        print("  " + problem)
    # `--strict` is for release checks: every UI language must be complete.
    if "--strict" in sys.argv:
        sys.exit(1)
