# 릴리스 발행 절차

이 저장소는 CI로 발행하지 않는다. **생산자가 자기 기계에서 빌드해 자산을 올린다.**

이유는 rust png다. Skia의 rust 코덱은 Bazel로 서고, bazel이 hermetic clang과 Windows
SDK 묶음까지 받아 캐시가 15 GB까지 자란다. GitHub의 호스팅 Windows 러너는 SSD가
14 GB뿐이라 그 구성이 들어가지 않는다. 그리고 **발행하는 것은 rust 갈래다** —
luil이 `skia_use_rust_png_decode=true`를 요구 인자로 못 박았고, APNG를 읽는 코덱이
그것뿐이다.

1~6장은 `win-x64`의 절차다. `android-arm64`는 같은 스크립트를 Linux에서 돌리며,
다른 것만 7장에 모았다. `mac-arm64`는 Mac에서 돌리고 8장에, `ios-arm64`·`ios-arm64-simulator`도
Mac에서 돌리고 9장에 모았다.

## 1. 준비

```bash
git submodule update --init third_party/skia
git submodule update --init third_party/skia-externals/d3d12allocator
git submodule update --init third_party/skia-externals/spirv-cross
git submodule update --init third_party/skia-externals/spirv-headers
git submodule update --init third_party/skia-externals/libjpeg-turbo
git submodule update --init third_party/skia-externals/libwebp
git submodule update --init third_party/skia-externals/wuffs
git submodule update --init third_party/skia-externals/libpng
git submodule update --init third_party/skia-externals/zlib
git submodule update --init third_party/skia-externals/expat
git submodule update --init third_party/skia-externals/harfbuzz
git submodule update --init third_party/skia-externals/icu
git submodule update --init third_party/skia-externals/libavif
git submodule update --init third_party/skia-externals/libgav1
git submodule update --init third_party/skia-externals/libyuv
git submodule update --init third_party/skia-externals/libgrapheme
```

뒤의 일곱은 기능별 아카이브(SVG·텍스트·텍스트 fallback·Skottie·AVIF)의 것이다
(skia-build.md 6장). `unicodetools`는 UCD 디렉터리만 sparse로 받는다 — 명령은
skia-build.md 2장에 있다.

`gn`과 `ninja`는 `build_skia.ps1`이 알려진 자리에서 찾는다. 없으면 `-FetchTools`를
주거나 `third_party/skia-tools/`에 넣는다.

**`clang-cl`도 필요하다.** Skia 자신을 컴파일하는 것이 그것이다
(docs/skia-build.md 5.4). Visual Studio의 "C++ Clang tools for Windows" 구성 요소면
되고, 스크립트가 `gn/find_msvc.py`가 고른 VC 안에서 먼저 찾는다.

rust png 갈래는 `bazelisk.exe` 하나가 더 필요하다. **launcher(.cmd·.ps1)로는 안 된다** —
Skia의 `bazel_build.py`가 CreateProcess로 부르기 때문이다.

```powershell
winget install Bazel.Bazelisk
```

## 2. 빌드

두 구성을 **같은 png 갈래로** 세운다. 갈래가 어긋나면 소비자의 configure가 거른다.

```powershell
scripts\build_skia.ps1 -Configuration Release -RustPng
scripts\build_skia.ps1 -Configuration Debug   -RustPng
```

`-RustPng`을 빼면 libpng 갈래가 선다. **발행하는 것은 그쪽이 아니다** — 물러설
자리로만 둔다 (README). 그쪽으로 만든 zip은 이름에 `-libpng`이 붙어 구별된다.

## 3. 검증

```powershell
scripts\verify_skia_root.ps1
```

산출물·GN args·도구사슬·CRT·C++ ABI를 모두 본다. 여기서 걸린 것을 패키징하지 않는다.

도구사슬을 바꾸었거나 판번을 올린 뒤에는 한 번 더 잰다.

```powershell
scripts\build_skia.ps1 -Configuration Release -RustPng -Toolchain msvc -OutputSuffix '-msvc'
scripts\bench_skia.ps1 -Configuration Release -Baseline '-msvc' -Candidate ''
```

`bench_skia.ps1`은 `tools/skia_probe.cpp`를 **MSVC로** 컴파일해 두 산출물에 각각
링크한다. 그래서 이것이 통과하는 것은 성능 비교인 동시에 소비자와의 호환성
검사다 — 소비자는 MSVC로 빌드하기 때문이다. 픽셀 비교도 함께 본다
(docs/skia-build.md 5.4).

패키징한 뒤에는 **기능을 하나씩 떼어** 링크하고 돌린다. 기존 목록만 링크한 base가
앞 판번과 같은 크기여야 하고, 기능마다 그 아카이브만 더해 링크·실행이 서야 한다
(skia-build.md 6.9).

```powershell
scripts\probe_features.ps1 -PackageRoot build\skia-package -Configuration Release -BaselineRoot <앞 판번을 푼 자리>
scripts\probe_features.ps1 -PackageRoot build\skia-package-debug -Configuration Debug -BaselineRoot <앞 판번 Debug>
```

## 4. 패키징

```powershell
scripts\pack_skia.ps1 -Configuration Release -Archive
scripts\pack_skia.ps1 -Configuration Debug -Destination build\skia-package-debug -Archive
```

구성마다 zip이 하나씩 나온다. 헤더와 고지는 양쪽에 같은 것이 들어 있고, 소비자의
`fetch_skia.ps1`이 둘을 한 루트로 합친다.

이름에 **패키지 판번**이 들어간다 (`...-55ad93ee3cf7-r1-win-x64-release.zip`).
Skia commit만으로는 같은 소스를 다시 세운 두 패키지를 가리지 못하기 때문이다 —
r1은 MSVC로 세운 것(번호를 붙이기 전이라 이름에 번호가 없다), r2는 clang-cl로 세워
CPU 래스터 파이프라인이 SIMD 경로로 서는 것이다. 번호는 `pack_skia.ps1`의
`$package_revisions`에 **대상마다 따로** 있고 `-PackageRevision`으로 덮어쓸 수 있다.

판번은 Skia commit마다 1부터 다시 센다. 아래는 위가 최신이다.

| 대상 | 판번 | 무엇인가 |
| --- | --- | --- |
| `win-x64`·`mac-arm64`·`ios-arm64`·`ios-arm64-simulator`·`android-arm64` | 160 r1 (`55ad93ee3cf7`) | Skia 160. 상류가 지운 libavif 코덱을 패치로 되살려 AVIF가 그대로 읽힌다. 소비자는 flush 뒤에 `abandoned()`를 확인한다 ([skia-build.md](skia-build.md) 7.4) |
| `mac-arm64`·`ios-arm64`·`ios-arm64-simulator` | 157 r1 (`174579d74ec7`) | m157 브랜치 머리로 옮겼다 — 체리픽 38개, 대부분 메모리 안전 수정. 공개 헤더·`DEPS`·패치는 그대로다 ([skia-build.md](skia-build.md) 7.3) |
| `mac-arm64`·`ios-arm64`·`ios-arm64-simulator` | 157 r1 (`b94213a11b3a`) | 첫 macOS·iOS 패키지 |
| `win-x64` | 157 r1 | Skia 157. 텍스트 fallback(libgrapheme) 아카이브를 더했다. rust 아카이브의 중복을 걷었고, 다시 싸면 같은 zip이 나온다 |
| `android-arm64` | 157 r1 | 위와 같다. 더해 `--allow-multiple-definition`이 필요 없고, Bazel의 rust 쪽도 NDK r27d다 |
| `win-x64` | r3 | 기능별 아카이브(SVG·텍스트·Skottie·AVIF)와 Release 심볼 자산을 더했다. 그리고 Debug의 디버그 정보에서 생산자 경로를 걷었다 (아래) |
| `android-arm64` | r2 | 기능별 아카이브(SVG·텍스트·Skottie·AVIF)를 더했다. `libskia.a`가 pathops를 담는다 |
| `win-x64` | r2 | clang-cl로 세워 SIMD 경로로 선다 (r1은 MSVC). **Debug 자산에 사용자 이름이 실려 있다** |
| `android-arm64` | r1 | 첫 Android 패키지 |

경로를 걷은 r3은 기능이 r2와 같아(시험 이미지 일곱 장의 픽셀이 바이트까지 같다)
그것만으로는 다시 내지 않고, 기능별 아카이브와 함께 처음 낸다. 무엇을 막았는지는
[skia-build.md](skia-build.md) 8.7에 있다. 기존 기능은 그대로다 — `bench_skia.ps1`로 r2와
맞대어 픽셀이 바이트까지 같고, 기존 목록만 링크한 실행 파일이 r2와 같은 크기다.

160 r1 (2026-12-22):

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `...-55ad93ee3cf7-r1-win-x64-release.zip` | 21.2 MB | 72.6 MB |
| `...-55ad93ee3cf7-r1-win-x64-debug.zip` | 151.0 MB | 569.4 MB |
| `...-55ad93ee3cf7-r1-win-x64-release-symbols.zip` | 86.1 MB | 346.1 MB |

157 r1 (2026-10-21):

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `...-b94213a11b3a-r1-win-x64-release.zip` | 21.1 MB | 72.5 MB |
| `...-b94213a11b3a-r1-win-x64-debug.zip` | 148.2 MB | 558.6 MB |
| `...-b94213a11b3a-r1-win-x64-release-symbols.zip` | 84.9 MB | 340.9 MB |

r3보다 작은 것은 rust 아카이브에 겹쳐 들던 Skia 오브젝트를 걷었기 때문이다
(skia-build.md 8.5). 152 r3:

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `...-r3-win-x64-release.zip` | 24.8 MB | 86 MB |
| `...-r3-win-x64-debug.zip` | 157.9 MB | 605 MB |
| `...-r3-win-x64-release-symbols.zip` | 87.8 MB | 352 MB |

기능 아카이브를 빼고 같은 것을 싼 r3(발행하지 않은 첫 r3 빌드)은 19.6 MB · 112.6 MB였다.
늘어난 것이 기능별 아카이브와 모듈 헤더다. 심볼 자산은 **기본 zip과 따로** 올린다 —
기본 내려받기 크기는 그대로다 (skia-build.md 6.7).

실측 (Skia 152, r2):

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `...-release.zip` | 20.5 MB | 75 MB |
| `...-debug.zip` | 136 MB | 541 MB |

r1(MSVC)보다 작다 — Release가 25.7 MB에서, Debug가 204 MB에서 줄었다. lld-link가
같은 코드를 더 작은 아카이브로 내기 때문이며, 담긴 것은 그대로다.

`pack_skia.ps1`은 각 zip의 SHA-256을 마지막에 찍는다. **그 값이 다음 단계에 필요하다.**

**같은 빌드를 다시 싸면 같은 zip이 나온다** (2026-10-20부터). `packaged_at`은 지금
시각이 아니라 담는 빌드의 `built_at` 중 가장 늦은 것이고(`SOURCE_DATE_EPOCH`가 있으면
그것), zip 항목은 경로 순서로 정렬되고 시각이 그 값 하나로 고정된다. 그래서 고지 하나를
고쳐 다시 싸면, 해시가 바뀐 것이 곧 내용이 바뀐 것이다. 전제는 같은 빌드 산출물과 같은
pwsh·.NET 판번이다 (Deflate의 출력이 .NET에 달려 있다). 두 대상 모두 두 번 싸서 해시가
같은 것을 확인했다.

crate 고지를 걷지 못하면 스크립트는 **멈춘다.** 고지 없이 배포하지
않는 것이 이 스크립트의 목적 중 하나다.

## 5. 릴리스

태그는 Skia의 밀번과 commit과 패키지 판번으로 짓는다: `skia-160-55ad93ee3cf7-r1`.
판번이 붙는 이유는 자산 이름과 같다 — 같은 Skia commit을 다시 세운 것이 서로 다른
물건일 수 있고, 태그가 자산이 놓이는 자리를 정하기 때문이다.

```powershell
gh release create skia-160-55ad93ee3cf7-r1 `
    build\skia-prep-55ad93ee3cf7-r1-win-x64-release.zip `
    build\skia-prep-55ad93ee3cf7-r1-win-x64-debug.zip `
    build\skia-prep-55ad93ee3cf7-r1-win-x64-release-symbols.zip `
    --target <원격에 있는 commit의 전체 SHA> `
    --title "Skia 160 (55ad93ee3cf7) win-x64 r1" `
    --notes-file NOTES.md
```

**릴리스 본문은 Markdown으로 따로 쓴다.** `VERSION.json`을 `--notes-file`로 넘기면
JSON이 서식 없이 그대로 노출된다 (android-arm64 r1에서 그랬다). 본문에는 대상·Skia
commit·도구사슬·판번이 무엇을 바꿨는가·자산의 SHA-256·소비자가 지킬 것을 적고,
`VERSION.json` 자체는 패키지 안에 있으므로 본문에 싣지 않는다.

`gh`가 없으면 GitHub의 릴리스 화면에서 zip 둘을 끌어다 놓아도 된다. 릴리스 자산은
파일 하나에 2 GB까지라 204 MB짜리 Debug도 그대로 올라간다.

```powershell
winget install GitHub.cli
```

자산이 놓이는 자리는 태그로 정해진다.

```
https://github.com/yuldK/skia-prep/releases/download/<태그>/<파일 이름>
```

**저장소가 공개여야 한다.** 소비자의 `fetch_skia.ps1`은 인증 없이 내려받는다.

GitHub이 아닌 자리(사내 파일 서버 등)에 올려도 된다. 소비자 쪽이 보는 것은
`asset_base_url` 하나뿐이다.

## 6. 소비자 핀 갱신

`luil`의 `third_party/skia-prep.json`을 새 값으로 고친다.

```json
{
    "tag": "skia-160-55ad93ee3cf7-r1",
    "asset_base_url": "https://github.com/yuldK/skia-prep/releases/download/skia-160-55ad93ee3cf7-r1",
    "png_codec": "rust",
    "skia_commit": "55ad93ee3cf7868fa1c93d0f079962eca852615f",
    "package_revision": 1,
    "assets": {
        "Release": {
            "file": "skia-prep-55ad93ee3cf7-r1-win-x64-release.zip",
            "size": 22191228,
            "sha256": "fbf439cb7a0c83f72ddc75bd3af0a6e3cffe060c6431160597832168a19ab92a"
        },
        "Debug": {
            "file": "skia-prep-55ad93ee3cf7-r1-win-x64-debug.zip",
            "size": 158306842,
            "sha256": "1e775959df9ddbca6e1951da6f99977cf98e520863959450eeb04c98a7f91907"
        }
    },
    "optional_assets": {
        "ReleaseSymbols": {
            "file": "skia-prep-55ad93ee3cf7-r1-win-x64-release-symbols.zip",
            "size": 90233977,
            "sha256": "92022fe5e1602d91fb0ba97646cacc20ef79d7d526ba492fc66671354d74007f"
        }
    }
}
```

같은 `skia_commit`을 다시 세우면 `tag`와 파일 이름만 바뀐다 (152의 r2→r3이 그랬다).
**그래서 판번이 있다** — 소스가 같고 빌드가 다른 두 패키지를 commit만으로는 가리키지 못한다.

`sha256`은 4단계가 찍은 값 그대로다. 값이 어긋나면 `fetch_skia.ps1`이 받은 파일을
버리고 멈춘다 — 판번 고정이 이 파일 하나로 끝나는 이유다.

마지막으로 소비자 쪽에서 한 번 돌려 본다.

```powershell
scripts\fetch_skia.ps1 -Configuration Debug,Release -Force
```

## 7. Android 패키지

준비와 이유는 [skia-build.md](skia-build.md) 8장에 있다. 요약하면 **WSL2에서**, 저장소를
Linux 파일 시스템(`~/`)에 받아 `pwsh`로 같은 스크립트를 돌린다. **Apple Silicon Mac에서도
같다** (8.8) — 그때는 `pack_skia.ps1`에 `-Destination build/skia-package-android-arm64`(Debug는
`build/skia-package-android-arm64-debug`)를 주어 mac 패키지와 자리를 가른다.

```bash
git submodule update --init third_party/skia
git submodule update --init third_party/skia-externals/vulkanmemoryallocator
git submodule update --init third_party/skia-externals/freetype
git submodule update --init third_party/skia-externals/expat
git submodule update --init third_party/skia-externals/libjpeg-turbo
git submodule update --init third_party/skia-externals/libwebp
git submodule update --init third_party/skia-externals/wuffs
git submodule update --init third_party/skia-externals/libpng
git submodule update --init third_party/skia-externals/zlib
# 기능별 아카이브의 것(harfbuzz·icu·libavif·libgav1·libyuv·libgrapheme, unicodetools)은 1장과 같다

pwsh scripts/build_skia.ps1 -Target android-arm64 -Configuration Release -RustPng
pwsh scripts/build_skia.ps1 -Target android-arm64 -Configuration Debug   -RustPng
pwsh scripts/verify_skia_root.ps1 -Target android-arm64
pwsh scripts/pack_skia.ps1 -Target android-arm64 -Configuration Release -Archive
pwsh scripts/pack_skia.ps1 -Target android-arm64 -Configuration Debug -Destination build/skia-package-debug -Archive
```

`verify_skia_root.ps1`이 Android에서 따로 보는 것은 아카이브의 CPU다 — rust 아카이브가
조용히 x86_64로 서는 실패를 여기서 잡는다. `pack_skia.ps1`은 압축 전에 이 기계의
경로가 패키지에 남았는지 훑고, 남았으면 멈춘다 (skia-build.md 8.7).

**기기에서 한 번 돌린다.** 링크까지는 스크립트가 보지만 실행은 보지 못한다.
`tools/android_probe.cpp`를 패키지에 링크해 `adb`로 올린다 (세우는 명령은 그 파일
머리에 있다). 넷이 모두 `OK`여야 올린다.

**기능 probe도 기기에서 돌린다.** `probe_features.ps1 -Target android-arm64`가 기능마다
실행 파일을 세우고(실행하지는 않는다), adb로 올려 돌린다. 시험 이미지가 박혀 있어 실행
파일 하나로 돈다. r2는 android_probe와 기능 probe 열 갈래가 Release·Debug 모두 통과했고,
157 r1과 160 r1은 `text_fallback`을 더한 열한 갈래가 통과했다 (160은 에뮬레이터와 실기기에서).

실측:

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `skia-prep-55ad93ee3cf7-r1-android-arm64-release.zip` (Skia 160, Mac에서) | 18.6 MB | 60.0 MB |
| `skia-prep-55ad93ee3cf7-r1-android-arm64-debug.zip` | 57.9 MB | 280.6 MB |
| `skia-prep-174579d74ec7-r1-android-arm64-release.zip` (Skia 157, Mac에서) | 18.5 MB | 59.8 MB |
| `skia-prep-174579d74ec7-r1-android-arm64-debug.zip` | 57.2 MB | 276.9 MB |
| `skia-prep-b94213a11b3a-r1-android-arm64-release.zip` (Skia 157) | 18.5 MB | 59.8 MB |
| `skia-prep-b94213a11b3a-r1-android-arm64-debug.zip` | 57.2 MB | 276.7 MB |
| `skia-prep-0873ec164a06-r1-android-arm64-release.zip` | 16.3 MB | 54 MB |
| `skia-prep-0873ec164a06-r1-android-arm64-debug.zip` | 48.1 MB | 225 MB |
| `skia-prep-0873ec164a06-r2-android-arm64-release.zip` | 21.3 MB | 71 MB |
| `skia-prep-0873ec164a06-r2-android-arm64-debug.zip` | 66.9 MB | 327 MB |

**태그에 대상을 넣는다.** 판번을 대상마다 따로 세므로 `skia-157-b94213a11b3a-r1`은
Windows의 r1과 겹친다.

```powershell
gh release create skia-157-b94213a11b3a-android-arm64-r1 `
    \\wsl.localhost\Ubuntu-24.04\home\<사용자>\skia-prep\build\skia-prep-b94213a11b3a-r1-android-arm64-release.zip `
    \\wsl.localhost\Ubuntu-24.04\home\<사용자>\skia-prep\build\skia-prep-b94213a11b3a-r1-android-arm64-debug.zip `
    --title "Skia 157 (b94213a11b3a) android-arm64 r1" `
    --notes-file NOTES.md
```

`NOTES.md`는 Markdown 본문이다 (5장). `--target`을 줄 때는 전체 SHA(40자)나 브랜치
이름을 준다 — 짧은 SHA는 GitHub API가 `HTTP 422`로 거부한다.

**Latest가 바뀐다.** `gh`는 새 릴리스를 Latest로 표시하므로, Android 릴리스를 내면
저장소 첫 화면의 Latest가 Android 자산이 된다. luil의 핀은 태그를 직접 가리키므로
받는 데는 영향이 없다. Windows 릴리스를 Latest로 두려면 `--latest=false`를 준다.

Windows의 태그(`skia-157-b94213a11b3a-r1`)에는 대상을 넣지 않는다. 대상을 넣기 전에 지은
152의 이름(`skia-152-0873ec164a06-r2`)과 같은 꼴을 지켜 luil의 핀이 그대로 읽힌다.

luil에는 아직 Android 핀이 없다. luil이 Android를 세우기 시작할 때 이 자산을 가리키는
핀을 따로 둔다 — Windows 핀(`third_party/skia-prep.json`)은 `target`이 `win-x64`로
고정돼 있다.

## 8. macOS 패키지

준비와 이유는 [skia-build.md](skia-build.md) 9장에 있다. **Apple Silicon Mac에서**, Xcode가
`xcode-select`로 골라진 상태로 같은 스크립트를 `pwsh`로 돌린다.

```bash
pwsh scripts/build_skia.ps1 -Target mac-arm64 -Configuration Release -RustPng
pwsh scripts/build_skia.ps1 -Target mac-arm64 -Configuration Debug   -RustPng
pwsh scripts/verify_skia_root.ps1 -Target mac-arm64
pwsh scripts/pack_skia.ps1 -Target mac-arm64 -Configuration Release -Archive
pwsh scripts/pack_skia.ps1 -Target mac-arm64 -Configuration Debug -Destination build/skia-package-debug -Archive
pwsh scripts/probe_features.ps1 -Target mac-arm64 -PackageRoot build/skia-package -Configuration Release
pwsh scripts/probe_features.ps1 -Target mac-arm64 -PackageRoot build/skia-package-debug -Configuration Debug
```

`verify_skia_root.ps1`이 mac에서 따로 보는 것은 아카이브의 CPU와 배포 하한(macOS 11)이다.
`pack_skia.ps1`은 rust 아카이브를 걷는 데 Bazel이 받아 둔 `llvm-objcopy`를 쓴다 — Bazel
캐시를 지웠다면 `-ObjcopyPath`로 다른 LLVM의 것을 준다 (skia-build.md 9.5).

**기능 probe가 이 Mac에서 바로 돈다.** Android와 달리 기기가 따로 없다. 열한 갈래가
Release·Debug 모두 `passed`여야 올린다. `metal` 갈래가 이 Mac의 GPU로 Ganesh를 돌린다.

160 r1 (`55ad93ee3cf7`, 2026-12-22):

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `skia-prep-55ad93ee3cf7-r1-mac-arm64-release.zip` | 11.6 MB | 32.7 MB |
| `skia-prep-55ad93ee3cf7-r1-mac-arm64-debug.zip` | 181.6 MB | 717.9 MB |

**태그에 대상을 넣는다** (7장과 같은 이유).

```bash
gh release create skia-160-55ad93ee3cf7-mac-arm64-r1 \
    build/skia-prep-55ad93ee3cf7-r1-mac-arm64-release.zip \
    build/skia-prep-55ad93ee3cf7-r1-mac-arm64-debug.zip \
    --title "Skia 160 (55ad93ee3cf7) mac-arm64 r1" \
    --latest=false \
    --notes-file NOTES.md
```

luil에는 아직 macOS 핀이 없다. luil이 macOS를 세우기 시작할 때 이 자산을 가리키는 핀을
따로 둔다. 소비자는 framework 다섯(`CoreFoundation`·`CoreGraphics`·`CoreText`·`Metal`·
`Foundation`)을 링크하고 `SK_METAL`을 정의한다 (skia-build.md 9.6).

## 9. iOS 패키지

준비와 이유는 [skia-build.md](skia-build.md) 10장에 있다. 8장과 같은 Mac에서, 대상 둘을 각각
세우고 싼다. 산출 자리가 겹치지 않게 `-Destination`을 대상마다 준다.

```bash
pwsh scripts/build_skia.ps1 -Target ios-arm64 -Configuration Release -RustPng
pwsh scripts/build_skia.ps1 -Target ios-arm64 -Configuration Debug   -RustPng
pwsh scripts/verify_skia_root.ps1 -Target ios-arm64
pwsh scripts/pack_skia.ps1 -Target ios-arm64 -Configuration Release -Destination build/skia-package-ios-arm64 -Archive
pwsh scripts/pack_skia.ps1 -Target ios-arm64 -Configuration Debug -Destination build/skia-package-ios-arm64-debug -Archive
pwsh scripts/probe_features.ps1 -Target ios-arm64 -PackageRoot build/skia-package-ios-arm64 -Configuration Release
```

시뮬레이터는 `-Target ios-arm64-simulator`로 같고, probe는 부팅된 시뮬레이터에서 돈다
(`xcrun simctl boot "iPhone 18 Pro"`, 그리고 `-Simulator "iPhone 18 Pro"`). 기기용 probe는
링크까지만 본다. 열한 갈래가 모두 `passed`(시뮬레이터)·`built`(기기)여야 올린다.

160 r1 (`55ad93ee3cf7`, 2026-12-22):

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-release.zip` | 11.4 MB | 32.4 MB |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-debug.zip` | 181.5 MB | 717.6 MB |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-simulator-release.zip` | 11.5 MB | 32.6 MB |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-simulator-debug.zip` | 181.6 MB | 718.2 MB |

**태그에 대상을 넣는다** (7장과 같은 이유). 판번을 대상마다 세므로 기기와 시뮬레이터의 태그도
따로다: `skia-160-55ad93ee3cf7-ios-arm64-r1`, `skia-160-55ad93ee3cf7-ios-arm64-simulator-r1`.
`gh release create`의 꼴은 8장과 같고, `--latest=false`를 준다.

luil에는 아직 iOS 핀이 없다. 소비자는 framework 다섯을 링크하고 `SK_METAL`을 정의하며, 기기용과
시뮬레이터용을 섞지 않는다 (skia-build.md 10.4).
