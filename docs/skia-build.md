# Skia 준비 안내

luil은 Skia를 자동으로 내려받거나 빌드하지 않는다.

1~7장은 Windows 대상(`win-x64`)의 것이다. Android 대상(`android-arm64`)은 Linux에서
세우고, 다른 것만 8장에 모았다. macOS 대상(`mac-arm64`)은 Mac에서 세우고 9장에, iOS 대상
(`ios-arm64`·`ios-arm64-simulator`)도 Mac에서 세우고 10장에 모았다.

사용자가 1회 직접 빌드하고, CMake는 그 산출물을 검사해 연결만 한다.

이미 같은 인자로 빌드해 둔 Skia가 있다면 다시 빌드할 필요 없이 캐시 변수로 그 위치를 가리킨다.

```powershell
cmake --preset vs2026 `
    -DLUIL_SKIA_ROOT=<기존 Skia 트리> `
    -DLUIL_SKIA_BUILD_DEBUG=<Debug 산출물 디렉터리> `
    -DLUIL_SKIA_BUILD_RELEASE=<Release 산출물 디렉터리>
```

## 1. 필요한 것

| 항목 | 비고 |
| --- | --- |
| submodule | `git submodule update --init` 한 번으로 Skia와 external을 모두 받는다 |
| `gn` | Skia 빌드 생성기. 스크립트가 로컬에서 찾는다 |
| `ninja` | 1.13 이상. 스크립트가 로컬에서 찾는다 |
| Python 3 | 3.9 이상. Skia의 GN 스크립트가 사용한다 |
| `clang-cl` | **Skia를 컴파일하는 것이 이것이다** (5.4). Visual Studio의 "C++ Clang tools for Windows" 구성 요소면 된다. 스크립트가 로컬에서 찾는다 |
| MSVC | 헤더와 CRT는 여전히 MSVC의 것을 쓴다. clang-cl이 `-imsvc`로 읽는다 (5.4) |
| `bazelisk.exe` | **`-RustPng`을 줄 때만** 필요하다. 기본 구성에는 필요 없다. `.cmd`·`.ps1` launcher는 쓸 수 없다 (5.2) |

`clang-cl`을 찾는 순서는 아래와 같다. Visual Studio에 Clang 구성 요소가 깔려 있으면
대개 사용자가 할 일은 없다.

| 순서 | 자리 |
| --- | --- |
| 1 | `-ClangPath` 인자 |
| 2 | `third_party/skia-tools/llvm` |
| 3 | `gn/find_msvc.py`가 고른 VC 안의 `Tools/Llvm/x64` |
| 4 | 다른 Visual Studio 설치본의 같은 자리 (`vswhere`로 찾는다) |
| 5 | `Program Files/LLVM` |
| 6 | `PATH`의 `clang-cl.exe`에서 두 단계 올라간 자리 |

3이 먼저인 것이 중요하다. clang-cl은 자기 표준 라이브러리를 들고 오지 않고 MSVC의
헤더를 읽으므로, **Skia가 컴파일에 쓰는 MSVC와 같은 설치본의 clang**을 고르면 헤더와
컴파일러가 어긋날 자리가 없다.

`gn`과 `ninja`만 submodule 밖에 있다. 둘은 PATH에 없는 것이 보통이므로 `build_skia.ps1`이 아래 순서로 찾는다. 대개 사용자가 할 일은 없다.

| 순서 | `gn` | `ninja` |
| --- | --- | --- |
| 1 | `-GnPath` 인자 | `-NinjaPath` 인자 |
| 2 | `third_party/skia-tools/gn.exe` | `third_party/skia-tools/ninja.exe` |
| 3 | `third_party/skia/bin/gn.exe` | `third_party/skia/third_party/ninja/ninja.exe` |
| 4 | `third_party/skia/third_party/gn/gn.exe` | `third_party/skia/bin/ninja.exe` |
| 5 | - | Visual Studio 설치본 (`vswhere`로 찾는다) |
| 6 | `PATH` | `PATH` |

3~4는 Skia의 `bin/fetch-gn`·`bin/fetch-ninja`가 두는 자리다. Skia의 `.gitignore`가 그 경로를 모두 무시하므로 submodule이 dirty로 표시되지 않는다. 5는 Visual Studio가 CMake 지원과 함께 설치하는 `ninja`다.

자동 탐색은 1.13 미만의 `ninja`를 건너뛴다. `-NinjaPath`로 직접 준 것은 경고만 하고 그대로 쓴다.

어느 자리에도 없으면 찾아본 자리를 모두 적어 실패한다. 다음 둘 중 하나로 한 번만 채우면 된다.

- 브라우저로 받아 `third_party/skia-tools/`에 둔다. 저장소는 이 디렉터리를 추적하지 않는다.
  - `ninja`: `github.com/ninja-build/ninja`의 releases에서 `ninja-win.zip`
  - `gn`: CIPD 패키지 페이지에서 `gn/gn/windows-amd64` 최신본
- `-FetchTools`를 준다. 없는 것만 Skia의 `bin/fetch-gn`·`bin/fetch-ninja`로 내려받는다. **자동 취득이므로 기본값이 아니다.** 사람이 인자로 지시했을 때만 동작하고, 취득이 통제된 환경에서는 실패한다. 그 환경에서는 위의 브라우저 경로를 쓴다.

## 2. submodule 초기화

기본 구성에 필요한 것은 열여섯이다. 앞의 넷은 Skia와 렌더러가, 가운데 다섯은 이미지
코덱이, 뒤의 일곱은 기능별 아카이브(6장)가 쓴다.

```powershell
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

`icu`는 **헤더와 BiDi 조각으로만** 쓴다 (작업 트리 237 MB). ICU 전체를 컴파일하지도
데이터를 싣지도 않는다 — 실행 시점에 플랫폼의 ICU를 연다 (6.4). libgrapheme 갈래가
ICU의 BiDi 소스 몇 개만 컴파일해 담는다 (6.4의 fallback).

`unicodetools`는 libgrapheme이 빌드 때 읽는 UCD 표(`unicodetools/data/ucd/15.0.0`)만
쓴다. 저장소 전체는 수 GB이므로 그 디렉터리만 받는다.

```powershell
git submodule init third_party/skia-externals/unicodetools
git clone --filter=blob:none --no-checkout --sparse https://github.com/unicode-org/unicodetools.git third_party/skia-externals/unicodetools
git -C third_party/skia-externals/unicodetools sparse-checkout set unicodetools/data/ucd/15.0.0
git -C third_party/skia-externals/unicodetools checkout 66a3fa9dbdca3b67053a483d130564eabc5fe095
git submodule absorbgitdirs third_party/skia-externals/unicodetools
```

commit은 위의 다른 submodule처럼 이 저장소가 고정한 것이다 (`git submodule status`).

`libpng`과 `zlib`은 기본(libpng) png 구성만 쓴다. `-RustPng`으로 빌드한다면 둘은
필요하지 않다 (5.2).

commit은 Skia의 `DEPS`에 적힌 것과 같게 고정한다. **`libavif`·`libgav1`·`libyuv`만 예외다** —
Skia가 159에서 `DEPS`에서 지워 이 저장소의 핀이 유일하다 (157의 `DEPS`에 있던 commit 그대로다.
6.3). `libjpeg-turbo`·`libwebp`·`zlib`은
GitHub 대응물이 Skia의 `BUILD.gn`이 기대하는 구조와 달라(chromium 포크가 `jconfig.h`
같은 생성 파일을 함께 담는다) `chromium.googlesource.com`을, `libpng`은
`skia.googlesource.com`을 그대로 쓴다. `wuffs`·`libavif`는 GitHub 원본
(`google/wuffs-mirror-release-c`, `AOMediaCodec/libavif`)이 같은 commit을 담고 있어
그쪽을 본다. `libgav1`·`libyuv`는 GitHub 원본이 없어 `chromium.googlesource.com`이다.

test를 빌드할 때만 Catch2가 추가로 필요하다. 라이브러리만 빌드한다면 초기화하지 않아도 된다.

```powershell
git submodule update --init third_party/catch2
```

## 3. 빌드

```powershell
scripts\build_skia.ps1 -Configuration Release
scripts\build_skia.ps1 -Configuration Debug
```

Skia 자신은 **clang-cl로 컴파일된다** (5.4). 헤더와 CRT는 MSVC의 것을 그대로 쓰므로
소비자 쪽은 아무것도 바뀌지 않는다. MSVC로 세우려면 `-Toolchain msvc`를 준다. 그쪽은
CPU 래스터 파이프라인이 폭 1의 scalar 경로로 서므로, 견주어 볼 때가 아니면 쓰지
않는다.

두 도구사슬의 산출물을 나란히 두려면 `-OutputSuffix`로 자리를 가른다. `bench_skia.ps1`이
받는 것도 같은 값이다.

```powershell
scripts\build_skia.ps1 -Configuration Release -RustPng -Toolchain msvc -OutputSuffix '-msvc'
scripts\bench_skia.ps1 -Configuration Release -Baseline '-msvc' -Candidate ''
```

이미 준비해 둔 Skia 트리가 다른 자리에 있으면 `-SkiaRoot`로 가리킨다. CMake 쪽의
`LUIL_SKIA_ROOT`와 짝이 되는 손잡이다.

```powershell
scripts\build_skia.ps1 -Configuration Release -SkiaRoot D:\src\skia
```

이 스크립트는 external 배치, 패치 적용, `gn gen`, `ninja`를 순서대로 수행한다. **CMake와 CTest는 이 스크립트를 호출하지 않는다.** 빌드 체계가 자동으로 취득하는 경로를 만들지 않기 위한 구분이다.

`gn`과 `ninja`는 1장의 순서로 찾는다. 어느 자리에도 없으면 한 번 받거나 경로를 직접 준다.

```powershell
scripts\build_skia.ps1 -Configuration Release -FetchTools
scripts\build_skia.ps1 -Configuration Release -GnPath D:\tools\gn.exe -NinjaPath D:\tools\ninja.exe
```

`-FetchTools`는 없는 것만 받는다. 받은 자리는 다음 실행에서 그대로 찾으므로 처음 한 번이면 된다.

산출물은 `third_party/skia/out/skia-ui-release`와 `third_party/skia/out/skia-ui-debug`에 생긴다. CMake는 그 configure가 실제로 빌드하는 구성에 필요한 쪽만 요구한다 — Visual Studio generator는 기본 구성 목록에 Debug와 Release가 모두 있어 둘 다 필요하고, 단일 구성(Ninja 등)이나 `CMAKE_CONFIGURATION_TYPES`를 줄인 빌드는 그 구성의 것 하나면 된다.

빌드가 끝나면 검사할 수 있다.

```powershell
scripts\verify_skia_root.ps1
```

## 4. 스크립트가 하는 일

손으로 수행하거나 다른 환경에 옮길 때를 위해 내용을 남긴다.

### 4.1 external 배치

Skia는 `third_party/externals/<이름>`에서 external을 찾는다. Skia submodule을 수정하지 않기 위해 junction으로 연결한다.

```text
third_party/skia/third_party/externals/d3d12allocator  ->  third_party/skia-externals/d3d12allocator
third_party/skia/third_party/externals/spirv-cross     ->  third_party/skia-externals/spirv-cross
third_party/skia/third_party/externals/spirv-headers   ->  third_party/skia-externals/spirv-headers
third_party/skia/third_party/externals/libjpeg-turbo   ->  third_party/skia-externals/libjpeg-turbo
third_party/skia/third_party/externals/libwebp         ->  third_party/skia-externals/libwebp
third_party/skia/third_party/externals/wuffs           ->  third_party/skia-externals/wuffs
third_party/skia/third_party/externals/libpng          ->  third_party/skia-externals/libpng
third_party/skia/third_party/externals/zlib            ->  third_party/skia-externals/zlib
third_party/skia/third_party/externals/expat           ->  third_party/skia-externals/expat
third_party/skia/third_party/externals/harfbuzz        ->  third_party/skia-externals/harfbuzz
third_party/skia/third_party/externals/icu             ->  third_party/skia-externals/icu
third_party/skia/third_party/externals/libavif         ->  third_party/skia-externals/libavif
third_party/skia/third_party/externals/libgav1         ->  third_party/skia-externals/libgav1
third_party/skia/third_party/externals/libyuv          ->  third_party/skia-externals/libyuv
third_party/skia/third_party/externals/libgrapheme     ->  third_party/skia-externals/libgrapheme
third_party/skia/third_party/externals/unicodetools    ->  third_party/skia-externals/unicodetools
```

무엇이 필요한지는 GN args가 정한다. 스크립트가 인자 파일을 읽어 켜진 코덱의
external만 요구하므로, `-RustPng` 구성에서는 `libpng`·`zlib`을 묻지 않는다.

Skia 저장소의 `.gitignore`가 `third_party/externals`를 무시하므로 submodule이 dirty로 표시되지 않는다. junction을 만들 수 없는 환경은 `-CopyExternals`로 복사한다. Linux(Android 대상)에서는 junction 대신 symlink를 놓는다.

`tools/git-sync-deps`는 사용하지 않는다. DEPS의 나머지 external은 아래 GN args에서 전부 꺼져 있어 필요하지 않다.

### 4.2 패치

**모듈 패치 다섯은 언제나 건다** — 대상과 png 갈래에 무관하다. 다섯 모두 기능을 기존
아카이브와 떼어 놓기 위한 것이고, 이유는 6장에 있다.

```powershell
git -C third_party\skia apply ..\patches\skia-160-separable-avif.patch
git -C third_party\skia apply ..\patches\skia-160-skshaper-legacy-split.patch
git -C third_party\skia apply ..\patches\skia-160-runtime-icu-system.patch
git -C third_party\skia apply ..\patches\skia-160-module-archives.patch
git -C third_party\skia apply ..\patches\skia-160-separable-libgrapheme.patch
```

| 패치 | 하는 일 |
| --- | --- |
| `separable-avif` | Skia가 159에서 지운 libavif 코덱(`SkAvifCodec`)과 그 `third_party` 빌드 파일을 되살리고, skia 밖의 `avif_decoder`로 세운다 (`skia_prep_avif_archive`). SkCodec의 기본 목록에는 넣지 않는다 — 넣으면 모든 소비자가 libavif·libgav1·libyuv를 링크한다 (6.3) |
| `skshaper-legacy-split` | HarfBuzz·SkUnicode를 부르는 옛 SkShaper 함수를 `SkShaper_legacy.cpp`로 옮긴다. SVG가 부르는 `MakeFontMgrRunIterator`와 한 오브젝트였다 |
| `runtime-icu-system` | runtime ICU 로더가 Android의 `libicu.so`와 Windows의 `icu.dll`을 연다. 환경 변수 `SKIA_PREP_ICU_DISABLE`가 있으면 아무것도 열지 않는다 (6.4) |
| `module-archives` | 모듈 아카이브가 자기 오브젝트만 담는다. 그리고 `:skia`가 pathops를 직접 담는다 |
| `separable-libgrapheme` | skshaper의 `get_unicode()`가 libgrapheme을 시도하지 않는다. 그러지 않으면 옛 SkShaper 함수가 `SkUnicodes::Libgrapheme::Make`를 불러, fallback을 원하지 않는 text 소비자도 `skunicode_libgrapheme`을 링크해야 한다 (6.4) |

148이 요구하던 Direct3D `operator==` 패치는 152에서 필요 없어졌다 — `GrD3DBackendSurface.cpp`가 더 이상 가드 밖에서 그것을 부르지 않는다. Debug로 실측했다(그 실패는 `SK_DEBUG`가 켜진 구성에서만 드러난다).

`-RustPng` 구성은 두 개가 더 필요하다.

```powershell
git -C third_party\skia apply ..\patches\skia-160-bazel-rust-windows-outputs.patch
git -C third_party\skia apply ..\patches\skia-160-bazel-rust-windows-debug-crt.patch
```

Windows bazel은 `rust/png/ffi_rs.lib`과 `…/cxx_cc.lib`(MSVC 이름)을 내는데 GN의 복사 단계는 `libffi_rs.a`·`libcxx_cc.a`(Linux·mac 이름)를 찾는다. **bazel이 성공한 뒤** 복사에서 죽으므로 원인이 멀어 보인다. 출처 경로 두 줄만 바꾸고 목적지 이름은 그대로 두어, 소비자의 산출물 목록(luil의 `LUIL_SKIA_COMPONENTS`)은 바뀌지 않는다.

두 번째 패치는 Debug의 Bazel C++ bridge에도 `_DEBUG`와
`_ITERATOR_DEBUG_LEVEL=2`를 넘긴다. Skia의 Windows hermetic Clang toolchain은
`--compilation_mode=dbg`에서도 C++ CRT ABI를 `/MT`로 고정하므로, 이 인자가 없으면
Rust archive만 `MT_StaticRelease`·iterator level 0으로 남고 `/MTd` 소비자 링크가
LNK2038로 실패한다.

패치를 적용하면 Skia 작업 트리가 수정되므로 `git submodule status`에 `+`가 표시된다. 정상이다.

`MODULE.bazel.lock`도 함께 수정된 것으로 보인다. **이것은 패치와 무관하고 되돌릴
필요도 없다.** bazel이 입력 파일의 해시를 lock에 적어 두는데, `bazel/external/cxx/
BUILD.bazel.skia` 같은 파일이 Windows 체크아웃에서 CRLF로 놓이기 때문에 upstream이
LF로 계산해 둔 값과 어긋난다. 줄바꿈 하나의 문제이고, 이 저장소가 고정하는 것은
submodule의 commit이지 그 작업 트리가 아니다.

### 4.3 `gn gen`과 `ninja`

```powershell
gn gen third_party\skia\out\skia-ui-release `
    --script-executable=<python 경로> `
    --args="<third_party\skia-args\skia-ui-release.gn 내용을 한 줄로> clang_win=\"<LLVM 루트>\""
ninja -C third_party\skia\out\skia-ui-release skia
```

`clang_win` 한 줄이 Windows 도구사슬을 통째로 바꾼다 — `cl.exe`가 `clang-cl.exe`로,
`lib.exe`·`link.exe`가 `lld-link.exe`로 간다 (`gn/toolchain/BUILD.gn`). 짝이 되는
`clang_win_version`은 `$clang_win/lib/clang`의 최신 디렉터리에서 GN이 스스로 구하므로
주지 않는다. 인자 파일이 아니라 스크립트가 이 한 줄을 붙이는 이유는 값이 **이 기계의
경로**이기 때문이다. GN 문자열에서 역슬래시가 이스케이프 문자이므로 슬래시로 바꿔
넘긴다.

`ninja`가 끝나면 스크립트가 `toolchain.json`을 산출 디렉터리에 쓴다 (5.4).

`--script-executable`이 필요한 이유는 Skia의 `.gn`이 `script_executable = "python3"`로 되어 있는데 Windows의 `python3.exe`가 Microsoft Store 스텁인 경우가 많기 때문이다.

그것만으로는 모자란 자리가 하나 있다. Windows 도구사슬의 copy 도구는 `python3`을
이름으로 박아 둔다(`gn/toolchain/BUILD.gn`). `--script-executable`이 그 자리에 닿지
않아, PATH에서 먼저 걸리는 스텁이 9009로 끝난다. libgrapheme이 UCD 표를 복사하며
처음 드러났다. 스크립트는 찾은 Python 옆에 `python3.exe`가 있으면 그 디렉터리를 PATH
앞에 세운다. 손으로 세울 때도 같게 한다.

## 5. GN args에서 주의할 점

인자는 **두 파일이 한 벌**이다. 기본 파일(`skia-ui-release.gn`·`skia-ui-debug.gn`·
Android의 둘)에는 png와 zlib이 없고, `png-libpng.gn`이나 `png-rust.gn`
중 하나를 뒤에 이어 붙여 완성한다 (5.2). 스크립트가 이어 붙이며, 한 변수에 두 번
대입하면 gn이 거부하므로 겹치는 줄은 어느 쪽에도 없다.

스크립트는 이어 붙인 글에서 **주석을 지운 뒤** 한 줄로 만들어 `--args=`에 넘긴다.
한 줄이 되고 나면 `#` 뒤의 모든 것이 주석이 되어 그 아래 인자가 통째로 사라지는데,
사라진 인자는 오류가 아니라 **Skia의 기본값**이 된다 — 코덱은 기본이 켜짐이고
`skia_use_system_*`도 Release에서 켜짐이라, 증상이 "libpng의 `png.h`를 찾지 못한다"
같은 엉뚱한 자리에서 난다 (실측).

실측에서 걸린 항목만 기록한다.

| 항목 | 이유 |
| --- | --- |
| `skia_use_system_harfbuzz = false`<br>`skia_use_system_icu = false`<br>`skia_use_system_libjpeg_turbo = false`<br>`skia_use_system_libwebp = false`<br>`skia_use_system_libpng = false`<br>`skia_use_system_zlib = false` | 기본값이 `is_official_build && !is_canvaskit`(zlib은 `is_official_build`)이라 Release에서 자동으로 켜지고, 있지도 않은 시스템 라이브러리를 참조해 실패한다. 코덱 쪽은 include 경로가 통째로 비어 `png.h`·`jpeglib.h`를 못 찾는 컴파일 오류로 드러난다 |
| `skia_use_dng_sdk = false`<br>`skia_use_piex = false` | `skia_use_dng_sdk`의 기본값이 `!is_wasm && skia_use_libjpeg_turbo_decode && skia_use_zlib`이다. jpeg를 켠 뒤로는 명시하지 않으면 저절로 켜져 `dng_sdk`·`piex` external을 더 끌어온다 |
| `skia_use_jpeg_gainmaps = false` | 기본값이 `is_skia_dev_build`라 Debug 구성에서 켜지고, `optional("xml")`을 통해 expat external을 끌어온다 |
| `extra_cflags = [ "/MT" ]` / `[ "/MTd" ]` | 라이브러리의 `CMAKE_MSVC_RUNTIME_LIBRARY`와 맞춰야 한다. 어긋나면 LNK2038로 드러난다. clang-cl도 같은 스위치를 받는다 |
| `skia_enable_fontmgr_win` | 명시하지 않는다. Windows 기본값 `true`이며 `SkFontMgr_New_DirectWrite`가 여기에 의존한다 |
| `is_trivial_abi = false` | **clang으로 세우는 동안의 ABI 계약이다** (5.4). MSVC에서는 값이 무엇이든 무해했다 |
| `skia_use_partition_alloc = false` | 기본값이 `is_clang`이다. 도구사슬을 바꾸는 것만으로 켜져 `partition_alloc` external을 새로 요구하고 (없으면 `gn gen`이 거기서 죽는다), Skia 안의 `raw_ptr`을 noop에서 실물로 바꾼다 (실측) |
| `skia_use_system_expat = false`<br>(`skia_use_system_harfbuzz`·`skia_use_system_icu`도 같다) | `third_party/expat/BUILD.gn`의 기본값이 `is_official_build`다. 위의 코덱과 같은 함정이다 |
| `skia_pdf_subset_harfbuzz = false` | 기본값이 `skia_use_harfbuzz`다. PDF를 끄므로 지금은 뜻이 없지만, 켜 둔 채 PDF를 켜면 harfbuzz가 skia.lib 안으로 들어간다 |
| `skia_use_crabbyavif = false`<br>`skia_prep_avif_archive = true` | 앞엣것은 AVIF를 skia의 기본 디코더 목록에 넣고 CrabbyAvif를 요구한다. 뒤엣것(패치의 인자)이 libavif 디코더를 따로 된 아카이브로 세운다 (6.3). 158까지 있던 `skia_use_libavif`는 Skia에서 없어졌다 |
| `skia_use_runtime_icu = true` | SkUnicode가 ICU를 실행 시점에 연다. 기본 갈래(`skia_use_icu`만)는 ICU를 소스째 컴파일하고 Windows에서 `icudtl.dat`(수십 MB)를 실행 파일 옆에서 읽는다 (6.4) |
| `skia_use_libgrapheme = true` | ICU를 열 수 없는 플랫폼의 fallback(`skunicode_libgrapheme`)을 세운다. 기본 SkUnicode는 여전히 ICU다 — 이 인자는 아카이브 하나를 더할 뿐이다 (6.4) |
| `skia_enable_packed_422_yuv = false` | 157의 `.gn`이 켠다. 켜 두면 공개 정의 `SK_ENABLE_YUVA_PACKED_422`가 붙어 `SkYUVAInfo::PlaneConfig`에 `kYUYV`가 들고 인라인 함수가 달라진다. 소비자가 같은 정의 없이 헤더를 읽으면 라이브러리와 어긋난다. `verify_skia_root.ps1`이 이 인자를 막는다 |

코덱을 켜면 산출물도 늘어난다. luil `CMakeLists.txt`의 `LUIL_SKIA_COMPONENTS`가 그
목록이고 `scripts/verify_skia_root.ps1`이 같은 목록을 검사한다.

| 산출물 | 무엇인가 |
| --- | --- |
| `libjpeg.lib`·`libjpeg12.lib`·`libjpeg16.lib` | libjpeg-turbo 3.x가 정밀도(8·12·16bit)별로 같은 소스를 다시 컴파일해 셋이 난다 |
| `libwebp.lib`·`libwebp_sse41.lib` | SSE4.1 조각이 따로 난다 |
| `wuffs.lib` | gif 디코더다 |
| `libpng.lib`·`zlib.lib` | 기본(libpng) png 구성만 낸다 |
| `librust_png_ffi_rs.a`·`libcxx_cc.a` | `-RustPng` 구성만 낸다. bazel 산출물이라 확장자가 `.a`다 |

기능별 아카이브(SVG·텍스트·Skottie·AVIF)는 이 목록에 들지 않는다 — 쓰는 소비자만
더한다 (6장).

### 5.1 toolset과 Skia 빌드의 관계

Skia를 컴파일하는 것은 **clang-cl**이지만, 헤더와 CRT와 Windows SDK는 여전히 MSVC의
것이다 (5.4). 한 번 빌드한 산출물을 두 generator(VS2022·VS2026)가 공유한다.

MSVC는 v14x 계열 안에서 이진 호환을 보장하므로 이것이 성립한다. 정적 CRT를 양쪽 모두
`/MT`·`/MTd`로 맞추는 것이 전제다. MSVC의 주 버전이 바뀌어 이진 호환이 끊기면 Skia를
다시 빌드한다.

실측한 조합을 적어 둔다 (2026-09-11). Skia는 MSVC 14.44의 헤더로 컴파일했고,
그것에 링크한 소비자는 MSVC 14.51이었다 — v14x 안의 이진 호환이 실제로 성립하는 것을
`bench_skia.ps1`이 링크와 실행으로 확인했다.

### 5.2 png 코덱은 둘 중 하나다

Skia에는 png 디코더가 둘 있고 **동시에 켤 수 없다.** 어느 쪽으로 세웠는지는
`args.gn`에 남고, CMake가 그것을 읽어 링크할 산출물과 APNG 지원 여부를 정한다.

| | 기본 (`png-libpng.gn`) | `-RustPng` (`png-rust.gn`) |
| --- | --- | --- |
| 추가 도구 | 없다 | `bazelisk` |
| external | `libpng`·`zlib` | 없다 (bazel이 crate를 받는다) |
| APNG (움직이는 png) | **읽지 못한다.** 첫 frame만 나온다 | 읽는다 |
| 산출물 | `libpng.lib`·`zlib.lib` | `librust_png_ffi_rs.a`·`libcxx_cc.a` |

```powershell
scripts\build_skia.ps1 -Configuration Release -RustPng
```

- **cargo가 아니라 Bazel이다.** Skia 148의 `BUILD.gn`은
  `action("rust_all_ffi_bazel_build")`에서 `gn/bazel_build.py`를 부르고, 그 script가
  `bazelisk build //rust/png:ffi_rs`를 실행한다. rust 도구사슬은 bazel이 `rules_rust`로
  스스로 받으므로 rustup을 따로 깔지 않아도 된다. 대신 **bazel이 crate를 받을 수 있는
  네트워크**가 필요하다. 스크립트는 시작하기 전에 `bazelisk.exe`를 찾고, 없으면 설치
  방법을 적어 실패한다 — ninja가 한참 돌다가 죽는 것보다 낫다.
- **`bazelisk.exe`여야 한다. launcher로는 안 된다** (실측).
  `bazel_build.py`가 부르는 방식이 `subprocess.run(["bazelisk", ...])`, 곧
  CreateProcess다. `npm i -g @bazel/bazelisk`는 `bazelisk.cmd`·`bazelisk.ps1`만 두고
  실제 실행 파일은 `node_modules/@bazel/bazelisk/bazelisk-windows_amd64.exe`라는
  다른 이름으로 두는데, CreateProcess는 셸의 PATHEXT를 보지 않아 그 launcher를 찾지
  못한다 — 증상이 ninja 한복판의 `FileNotFoundError: [WinError 2]`다.
  가장 쉬운 길은 `gn`·`ninja`와 같은 자리에 두는 것이다.

  ```powershell
  copy node_modules\@bazel\bazelisk\bazelisk-windows_amd64.exe third_party\skia-tools\bazelisk.exe
  ```

  스크립트는 `third_party/skia-tools/bazelisk.exe`를 먼저 보고, 없으면 PATH에서
  **확장자가 `.exe`인 것만** 고른다. 찾은 자리는 ninja를 부르기 전에 PATH 앞에 세운다
  (`bazel_build.py`가 이름만으로 부르기 때문이다).
- **APNG를 읽는 코덱은 이쪽뿐이다.** `SkPngCodec.cpp`가 스스로 적어 두었다
  ("`SkPngCodec` doesn't support APNG"). gif와 webp의 애니메이션은 두 구성 모두에서
  된다 — 그쪽은 wuffs와 libwebp가 한다.
- **Debug와 Release는 같은 쪽으로 세운다.** 한쪽만 rust로 빌드하면 같은 실행 파일이
  구성에 따라 APNG를 읽거나 못 읽게 되므로 configure가 거른다.
- **알려진 구멍: rust crate의 라이선스 고지가 비어 있다.** 실행 파일에 넣는 제3자
  고지는 Skia 트리의 `third_party/externals/*`에서 원문을 읽는데
  (`cmake/generate_notices.cmake`), rust crate는 bazel이 자기 캐시에 받아 그 자리에
  없다. `-RustPng` 구성으로 배포한다면 `png`·`cxx` crate의 고지를 손으로 채워야 한다.
### 5.3 `-RustPng`이 요구하는 것 (2026-09-03 실측)

Skia 152에서 rust png는 **선다** (157에서도 같은 넷으로 선다). APNG가 두 장으로 디코드되고
(`frame_count() == 2`, 표시 시간 120 ms) 당시 소비자였던 skia-ui의 test가 전부 통과하는 것까지
확인했다. 필요한 것은 넷이다.

1. **`bazelisk.exe`** (1장). launcher로는 안 된다 — 5.2에 이유가 있다.
2. **`skia-160-bazel-rust-windows-outputs.patch`** — 스크립트가 `-RustPng`일 때만
   적용한다 (4.2).
3. **`skia-160-bazel-rust-windows-debug-crt.patch`** — Debug에서 Bazel C++ bridge를
   `/MTd` ABI(iterator level 2)로 맞춘다.
4. **`ws2_32`·`userenv`·`ntdll`** — `LUIL_SKIA_RUST_PNG_SYSTEM_LIBRARIES`가 rust
   갈래에서만 링크한다. rustc는 std가 쓰는 시스템 라이브러리를 `#[link]` 지시로
   심는데, bazel이 낸 정적 아카이브를 CMake가 직접 링크하면 그 지시가 링커에 닿지
   않는다. 실측한 미해결 기호 열여덟 개가 정확히 이 셋으로 떨어진다 — 소켓
   열다섯이 ws2_32, `GetUserProfileDirectoryW`가 userenv,
   `NtReadFile`·`RtlNtStatusToDosError`가 ntdll이다.

bazel은 rust 도구사슬과 crate를 스스로 받는다(rustup은 필요 없다). 대신 **네트워크와
디스크**가 든다 — hermetic clang과 Windows SDK 묶음까지 받아 캐시가 수십 GB까지
자란다. 쓰지 않을 구성이면 `bazel clean --expunge`로 통째로 비워도 된다.

#### 148에서는 왜 서지 않았는가 (기록)

버전을 되돌릴 일이 생기면 같은 자리를 두 번 파지 않도록 남긴다. 148의 Bazel Windows
toolchain은 Bzlmod 전환이 덜 되어 **길 둘이 모두 막혔다.**

- **hermetic clang**: `.bazelrc`가 늘 등록하는 `//toolchain:clang_windows_x64_toolchain`이
  쓰는 `@clang_windows_amd64`가 `MODULE.bazel`에 주석으로만 있었다. 되살려도
  `windows_toolchain_config.bzl`이 `external/clang_windows_amd64`를 문자열로 박아
  Bzlmod가 만드는 실제 이름과 어긋나 모든 컴파일이 죽었다.
- **MSVC**: `bazel/user/buildrc`(Skia가 `try-import`로 연 자리)에서 platform과 자동
  감지를 되돌리면 `@crates//:cxx_cc`까지 컴파일되지만, `//rust/png:ffi_rs`가 Skia
  자신의 C++를 끌어오고 Skia의 Bazel copts가 clang 전용이라 `cl.exe`가 거부했다.

152가 앞엣것을 고쳤다 — `MODULE.bazel`이 저장소를 선언하고,
`windows_toolchain_config.bzl`이 경로를 `label.repo_name`으로 분석 시점에 구한다.
149~151에는 둘 다 없다.

#### Debug CRT

rust 갈래의 Debug도 `/MTd` 소비자와 실제 링크했다. Bazel의 `dbg`는 최적화·디버그
정보 구성을 고를 뿐, 이 Skia 버전의 Windows hermetic Clang이 고정한 `/MT` ABI를
바꾸지 않는다. 두 번째 패치가 C++ bridge와 `cxx` archive에 `_DEBUG`와 iterator
level 2를 명시하고, `verify_skia_root.ps1`이 두 archive의 COFF 지시문을 검사한다.

### 5.4 도구사슬은 clang-cl이다 (2026-09-11)

**Skia 자신은 clang-cl로 컴파일한다. 소비자는 그대로 MSVC다.**

```powershell
scripts\build_skia.ps1 -Configuration Release -RustPng                    # clang-cl (기본)
scripts\build_skia.ps1 -Configuration Release -RustPng -Toolchain msvc    # 견줄 때만
```

#### 왜인가 — 처리 폭이 1이었다

Skia의 CPU 래스터 파이프라인(`SkRasterPipeline`)은 한 번에 여러 픽셀을 처리하도록
쓰여 있다. 그 "여러"를 만드는 벡터 형이 clang과 gcc의 확장이다.

```cpp
// src/opts/SkRasterPipeline_opts.h
#if defined(__clang__)
    template <int N, typename T> using Vec = T __attribute__((ext_vector_type(N)));
#elif defined(__GNUC__)
    ...
#endif

#if ...
#elif !defined(__clang__) && !defined(__GNUC__)
    #define SKRP_CPU_SCALAR
```

**둘 중 어느 것도 아니면 첫 판정에서 `SKRP_CPU_SCALAR`로 떨어진다.** MSVC로 세운
Skia는 여기 걸려 한 번에 픽셀 하나를 처리했다. `SkOpts::Init()`의 실행 시점 판정도
소용이 없다 — AVX2용으로 따로 컴파일되는 `SkOpts_ml3.cpp`(`/arch:AVX2`)조차 같은
판정에 걸려 scalar로 서기 때문이다. 게다가 그 판정에 걸리면 8비트 고정소수 경로
(`lowp`)는 **아예 만들어지지 않는다.** Skia가 그렇게 적어 두었다:

> We don't bother generating the lowp stages if we are: ... in scalar mode
> (MSVC, old clang, etc...)

clang-cl로 세우면 기본이 SSE2(폭 4)이고, `SkOpts::Init()`이 CPU를 보고 AVX2를
지원하면 `ml3` 갈래(폭 8, `lowp`는 16)로 바꿔 끼운다. 실측한 값이다.

| | MSVC | clang-cl |
| --- | --- | --- |
| `raster_pipeline_highp_stride` | 1 | 8 |
| `raster_pipeline_lowp_stride` | 1 | 16 |

시간은 아래와 같다 (Release, i9-13900KF의 P코어 하나에 묶어 5회 × 5반복 중 최소값,
`bench_skia.ps1`). 맞댄 두 산출물은 **`args.gn`이 `clang_win` 한 줄만 다르다** —
같은 Skia commit, 같은 인자, 같은 MSVC 헤더다.

| 재는 것 | MSVC | clang-cl | |
| --- | ---: | ---: | ---: |
| 4000×7000 → 1000×1750 cubic | 799.8 ms | 13.6 ms | **58.9배** |
| 같은 것, 표면 할당까지 포함 | 838.1 ms | 14.1 ms | 59.4배 |
| 4000×7000 → 500×875 cubic | 210.7 ms | 3.9 ms | 53.9배 |
| 4000×7000 → 1000×1750 linear | 317.9 ms | 4.1 ms | 78.1배 |
| png 디코딩 (37 MB) | 228.3 ms | 226.4 ms | 1.01배 |
| jpeg 디코딩 | 172.1 ms | 154.1 ms | 1.12배 |
| webp 디코딩 | 371.2 ms | 351.8 ms | 1.06배 |

Debug도 같은 방향이다 (`bench_skia.ps1 -Configuration Debug`). 4000×7000 cubic 축소가
2,587 ms에서 217 ms로 줄었다 (11.9배). Debug에서 배수가 작은 것은 `/Od`에서 벡터
코드가 손해를 크게 보기 때문이며, `/MTd` 링크와 실행이 성립하는 것을 여기서
확인한다.

폭이 8배인데 시간이 59배 줄어든 것이 이상해 보인다면, 파이프라인의 생김새가
답이다. 스테이지 하나하나가 간접 호출이고 그 호출이 **묶음 하나마다** 한 번이다.
폭이 1이면 픽셀마다 그 값을 온전히 치르므로, 벡터로 가며 줄어드는 것은 산술
8배만이 아니라 픽셀당 호출 횟수까지다.

바뀌지 않는 것도 분명하다. **디코딩은 거의 그대로다** — jpeg는 libjpeg-turbo의
어셈블리가, webp는 libwebp가, png는 bazel이 자기 clang으로 세우는 rust crate가
하는 일이라 GN 도구사슬과 무관하다. 이 변경이 사는 자리는 래스터 파이프라인이다.

#### MSVC 소비자와 어떻게 함께 서는가

clang-cl은 자기 표준 라이브러리를 들고 오지 않는다. Skia의 GN이 MSVC의 헤더를
`-imsvc`로 읽히고 링크할 CRT도 MSVC의 것을 가리키므로(`gn/skia/BUILD.gn`의
`_include_dirs`·`lib_dirs`), 나오는 아카이브의 C++ ABI는 MSVC의 것이다. 실측한
COFF 지시문이 두 도구사슬에서 **같다.**

```
/FAILIFMISMATCH:RuntimeLibrary=MT_StaticRelease     (Debug는 MTd_StaticDebug)
/FAILIFMISMATCH:_ITERATOR_DEBUG_LEVEL=0             (Debug는 2)
/FAILIFMISMATCH:_MSC_VER=1900
```

이름만 갈린다. MSVC의 CRT 헤더는 `/DEFAULTLIB:LIBCMT`를 pragma로 심고, clang-cl은
`/MT`를 보고 스스로 `/DEFAULTLIB:libcmt.lib`를 심는다. 가리키는 것은 같은
라이브러리이며 `verify_skia_root.ps1`이 두 형태를 모두 받는다.

여기에 **`is_trivial_abi = false`가 계약으로 붙는다.** 그 인자가 참이면 clang에서만
`SK_TRIVIAL_ABI=[[clang::trivial_abi]]`로 펼쳐져 `sk_sp` 같은 형의 호출 규약이
바뀌는데, MSVC로 컴파일되는 소비자에게는 그 속성이 없다. 같은 형이 서로 다른 ABI가
되고 링크는 성립한 채 런타임에 깨진다. MSVC로 세우던 동안에는 값이 무엇이든
무해했으므로 이 줄이 필요 없었다. GN 기본값도 `false`지만, 무해하지 않게 된 지금은
`third_party/skia-args/`가 명시하고 `verify_skia_root.ps1`이 참이면 실패시킨다.

`skia_use_partition_alloc`은 반대쪽 함정이다. 기본값이 `is_clang`이라 **도구사슬을
바꾸는 것만으로 저절로 켜진다.** 켜지면 `third_party/externals/partition_alloc`을
새로 요구해 `gn gen`이 그 자리에서 죽고(실측), 서더라도 Skia 안의 `raw_ptr`이 noop에서
실물로 바뀐다. 바꾸려는 것은 컴파일러 하나이므로 끈다.

#### 무엇으로 세웠는지 어떻게 아는가

`args.gn`은 "그렇게 gen했다"는 말이지 산출물의 사실이 아니고, CRT 지시문은 두
도구사슬이 똑같이 낸다. 그래서 검사가 셋이다.

1. `args.gn`의 `clang_win`이 비어 있지 않다.
2. `skia.lib`에 `.llvm_addrsig` section이 있다 — clang이 `-faddrsig`(기본값)로
   내는 LLVM 고유 section이다. 이름이 여덟 자를 넘어 COFF 문자열 테이블에 그대로
   들어가므로 바이트를 훑는 것만으로 판정된다 (32 MB에 50 ms).
3. `toolchain.json`이 산출물 옆에 있다. `build_skia.ps1`이 컴파일러·판번·MSVC·
   Windows SDK를 적어 두고, `pack_skia.ps1`이 그것을 패키지와 `VERSION.json`에
   싣는다. `args.gn`이 적지 못하는 것이 이것이라 파일을 따로 둔다.

앞의 둘은 `verify_skia_root.ps1`이 검사하며, **MSVC로 세운 산출물은 여기서 실패한다.**
의도한 것이다 — 링크는 되지만 소비자가 받는 물건으로는 다른 것이고, 그것을 모르고
발행하는 것이 이 스크립트가 막으려는 일이다. 견주려고 만든 MSVC 산출물은
`-OutputSuffix`로 다른 자리에 두고 검사에서 빼면 된다.

#### 재는 자리

```powershell
scripts\bench_skia.ps1 -Configuration Release
```

`tools/skia_probe.cpp`를 **MSVC로** 컴파일해 두 산출 디렉터리에 각각 링크하고
번갈아 돌린다. 그래서 이 스크립트가 통과하는 것은 성능 비교인 동시에
**MSVC 소비자와의 호환성 검사**다 — CRT도, C++ ABI도, 실제 런타임 동작도 여기서
함께 걸린다. 원본 이미지는 `tools/make_bench_source.py`가 Skia 없이 만든다.

재는 값이 흔들리면 `-AffinityMask`로 논리 코어 하나에 묶는다. 재는 것은 모두 한
갈래로 돌기 때문에, P코어와 E코어가 섞인 CPU에서는 어느 코어에 놓이는가만으로 몇 배가
갈린다 (실측한 기계가 그랬다). 스크립트는 늘 우선순위를 High로 올린다.

픽셀도 맞대어 본다. 채널 하나가 최대 2까지 갈리는 것을 통과로 두는데, 그것이
도구사슬의 오차가 아니라 **Skia가 벡터 경로에서 늘 내는 값**이기 때문이다. 위에
적은 대로 scalar에서는 `lowp`가 만들어지지 않아 8비트 블렌드까지 float로 돌지만,
벡터 코드에서는 그 `lowp`가 살아나고 그쪽의 `div255`가 "never wrong by more than 1"인
근사다. 프리멀티와 SrcOver처럼 그 연산이 겹치는 자리에서 최대 2가 난다. 실측에서
색 공간 변환(Display P3 → sRGB)과 디코딩 결과는 **바이트까지 같았다.**

### 5.5 rust png 인코더가 Windows 아카이브에 없었다 (2026-09-11 실측, r3에서 풀림)

r2까지 `args.gn`에 `skia_use_rust_png_encode = true`가 있는데도 `SkPngRustEncoder::Encode`가
`skia.lib`에 들어가지 않았다. 부르면 LNK2019가 났다.

Skia 152의 `BUILD.gn`에서 `:png_encode_rust`를 deps에 넣는 target이 `optional("xml")`
하나뿐이고(legacy SVG factory를 위한 자리다), r2는 `skia_use_expat = false`로 그 target을
껐다. libpng 쪽(`:png_encode_libpng`)은 `:skia` component가 직접 들고 있어 대칭이
아니다. upstream의 `chrome/m153`·`chrome/m154`·`main`도 같다 (2026-09-11에 읽어 확인).

**r3에서는 풀렸다.** SVG의 XML 파서 때문에 Windows도 `skia_use_expat = true`를 켜고
(6장), 그것이 `:xml`을 켜서 `:png_encode_rust`가 함께 들어온다. Android는 처음부터
그랬다 (시스템 폰트를 읽는 데 expat을 쓴다). 들어온 것은 skia.lib의 오브젝트 열둘
— rust png 인코더 셋, expat 셋, `SkXMLParser`·SVG canvas·XMP 여섯 — 이고, 모두
**부를 때만 링크된다.** 기존 목록만 링크한 소비자의 실행 파일은 r2와 크기가 같다 (6.6).

## 6. 기능별 아카이브 — SVG·텍스트·Skottie·AVIF (2026-10-20)

r3(win-x64)·r2(android-arm64)부터 패키지에 기능이 넷 더 든다. 원칙은 하나다.

> **기능을 쓰지 않는 소비자는 링크도 실행 파일 크기도 그대로다.**

그래서 새 기능은 모두 **기존 아카이브와 떨어진 아카이브**로 나온다. 기존 목록(core)만
링크하는 소비자는 새 아카이브 없이 그대로 링크되고, 기능 아카이브가 늘어도 실행 파일
크기가 바이트 수까지 그대로다 (6.6). 기능을 쓰는 소비자는 그 기능의 아카이브를 더한다. 목록의 원본은
`third_party/features.json`이고, 패키지의 `NOTICE.json`이 같은 표를 싣는다.

### 6.1 기능 표

| 기능 | win-x64 | android-arm64 | 기능 의존 | 소비자 정의 |
| --- | --- | --- | --- | --- |
| core | (5장의 목록, 그대로) | (8.4의 목록, 그대로) | — | 그대로 |
| svg | `svg.lib` `skshaper.lib` `skresources.lib` | `libsvg.a` `libskshaper.a` `libskresources.a` | core | 없음 |
| text | `skparagraph.lib` `skshaper.lib` `skunicode_icu.lib` `skunicode_core.lib` `harfbuzz.lib` | `libskparagraph.a` `libskshaper.a` `libskunicode_icu.a` `libskunicode_core.a` `libharfbuzz.a` | core | 아래 다섯 |
| text_fallback | `skunicode_libgrapheme.lib` | `libskunicode_libgrapheme.a` | core, text | 다섯 + `SK_UNICODE_LIBGRAPHEME_IMPLEMENTATION` (6.4) |
| skottie | `skottie.lib` `sksg.lib` `jsonreader.lib` `skresources.lib` `skshaper.lib` | `libskottie.a` `libsksg.a` `libjsonreader.a` `libskresources.a` `libskshaper.a` | core | 없음 |
| avif | `avif_decoder.lib` `libavif.lib` `libgav1.lib` `libyuv.lib` | `libavif_decoder.a` `libavif.a` `libgav1.a` `libyuv.a` | core | 없음 (등록, 6.3) |
| png·jpeg 인코드 | core에 있다 | core에 있다 | — | 없음 |

`mac-arm64`의 기능 아카이브는 이름까지 `android-arm64`와 같다. core만 다르다 — Windows처럼
`libexpat.a`가 없고(`libskia.a`가 담는다) freetype·libpng·zlib·cpu-features도 없다 (9.4).

- **시스템 라이브러리는 새로 들지 않는다.** text의 ICU는 실행 시점에 연다 —
  Windows는 `LoadLibraryExW`(System32의 `icu.dll`), Android는 `dlopen`(`libicu.so`).
  import 라이브러리도, `-licu`도 없다.
- svg와 skottie가 공유하는 `skshaper`·`skresources`는 한 번만 링크하면 된다.
  skottie는 skshaper 없이 링크되지 않는다 (실측). svg는 이 시험에서 `skresources`
  없이도 섰지만, `SkSVGDOM.h`가 그 헤더를 열고 `DataURIResourceProviderProxy` 같은
  것을 쓰면 필요하므로 목록에 둔다.
- **텍스트의 소비자 정의**: `SK_SHAPER_PRIMITIVE_AVAILABLE`,
  `SK_SHAPER_HARFBUZZ_AVAILABLE`, `SK_SHAPER_UNICODE_AVAILABLE`, `SK_UNICODE_AVAILABLE`,
  `SK_UNICODE_ICU_IMPLEMENTATION`. skshaper·skunicode의 public_config가 붙이는 것과 같고,
  `SkShaper.h`와 `FactoryHelpers.h`가 이것으로 선언을 가른다. **클래스 배치는 바꾸지
  않는다** — 텍스트를 쓰지 않는 소비자는 주지 않아도 된다. 레거시 SkShaper 함수를 끄는
  `SK_DISABLE_LEGACY_SKSHAPER_FUNCTIONS`는 **주지 않는다** — SkShaper의 순수 가상
  함수를 없애 vtable이 바뀐다.
- Windows의 `expat.lib`는 싣지 않는다. 같은 오브젝트가 skia.lib 안에 있다
  (skia.lib는 complete static library라 의존하는 external을 담는다 — libjpeg·libwebp·
  wuffs도 그렇다). SVG의 XML 파서는 그쪽에서 링크된다.

새 공개 헤더는 패키지 루트에서 같은 상대 경로다: `modules/{svg,skshaper,skunicode,
skparagraph,skottie,sksg,skresources}/include/`와 `modules/skshaper/utils/FactoryHelpers.h`.
그 헤더들은 Skia 내부 헤더를 연다 — `SkSVGDOM.h`가 `SkSVGIDMapper.h`를 거쳐
`src/core/SkTHash.h`를, skottie의 `TextShaper.h`가 `modules/skottie/src/text/*.h`를.
`pack_skia.ps1`이 include를 따라가 그 열하나를 함께 싣는다. 인코더·AVIF의 헤더
(`include/encode/`, `include/codec/SkAvifDecoder.h`)는 원래 `include/`에 있었다.

### 6.2 링크 순서

- **Windows**: `link.exe`는 순서를 보지 않는다. core 목록 뒤에 기능 아카이브를 더하면 된다.
- **Android**: 157 r1부터 아카이브 사이에 겹치는 정의가 없다 — 기능 아카이브는
  `module-archives` 패치(아래)로, rust 아카이브는 실을 때 걷어서(8.5). 그래서
  `-Wl,--allow-multiple-definition`이 더는 들지 않고 순서도 정의를 고르지 않는다.
  실측한 순서는 core(rust 둘 제외) → 기능 아카이브(`features.json`의 순서) → rust 둘이다.

  ```
  libskia.a libskcms.a libjpeg*.a libwebp*.a libwuffs.a libfreetype2.a libexpat.a libpng.a
  libzlib.a libcpu-features.a  <기능 아카이브>  librust_png_ffi_rs.a libcxx_cc.a
  -landroid -llog
  ```

`module-archives` 패치가 없던 첫 빌드에서는 `skia_component`(complete static library)가
의존하는 것을 모두 빨아들였다 — skshaper·skparagraph가 HarfBuzz 오브젝트 76개를,
svg·sksg·skottie가 `:pathops`를 통해 skia의 core 오브젝트 약 300개를. 같은 오브젝트라
링크는 되지만 "어느 아카이브가 무엇을 담는가"가 흐려져 기능별로 떼는 표가 성립하지
않는다. 패치가 모듈에 `complete_static_lib = false`를 주고 `:pathops` 의존을 뺀다. 대신
`:skia`가 pathops를 직접 담는다. 그전에는 Windows 전용인 `:xps`를 통해서만 들어와,
**Android r1의 `libskia.a`에는 `SkPathOps`의 정의가 없었다** (`Op()`를 부르면 링크가
깨졌다). 이제 두 대상 모두에 있고, 부를 때만 링크된다.

### 6.3 AVIF — 기본 디코더 목록에 없다

백엔드는 **libavif + libgav1(AV1 디코더) + libyuv**다. 시스템 의존성은 없다.

**이 코덱은 이제 상류에 없다.** Skia는 159에서 `SkAvifCodec`과 세 라이브러리의 빌드 파일·
`DEPS` 항목을 지웠다 (`c6401a0841`, 2026-10-29 — Chromium은 CrabbyAvif를 직접 쓰고 Android는
`SkCrabbyAvifCodec`을 쓴다). 남은 CrabbyAvif(Rust)는 Android 프레임워크 빌드에서만 서고
(`BUILD.gn`의 주석) dav1d는 트리에 없어, 독립 빌드에서 AVIF를 읽을 길이 없다. 그래서
`separable-avif` 패치가 지워지기 직전의 소스를 되살린다. 소비자가 보는 것 — `SkAvifDecoder.h`,
아카이브 이름 넷 — 은 157과 같다.

되살린 것에서 고친 줄은 하나다. 160의 `SkCodec`은 디코드마다 frame holder에 frame을 묻는데
(`34b5208ade`), 정지 이미지에서 이 코덱의 frame 목록은 비어 있다. Debug는 `SkASSERT`에서 멈추고
Release는 빈 vector를 짚었다 (Release는 우연히 통과했다 — Debug probe가 잡았다).
`FrameHolder::frame()`이 없는 번호에 `nullptr`을 돌려주게 했다. 같은 commit이 `SkWebpCodec`과
`SkCrabbyAvifCodec`에 한 것과 같다.

그 대가로 **우리가 돌볼 것이 둘 생겼다.**

- 세 라이브러리의 보안 수정을 상류의 `DEPS`가 더는 알려 주지 않는다. libavif·libgav1·libyuv의
  릴리스를 직접 본다.
- Skia를 올릴 때마다 `SkAvifCodec.cpp`가 `SkCodec`의 내부와 맞는지 본다. 컴파일만으로는
  모자라다 — 위의 것은 컴파일도 Release 실행도 지나갔다. **Debug probe까지 돌린다.**

기본 디코더 목록에는 넣지 않는다. 넣으면 AVIF를 쓰지 않는 소비자도 세 라이브러리를 링크해야
한다. `skia_prep_avif_archive`가 `SkAvifCodec.cpp`를 `avif_decoder`에 따로 세운다.
**쓰는 소비자가 고른다.** 둘 중 하나다.

```cpp
#include "include/codec/SkAvifDecoder.h"

// 1. 등록한다. 이후의 SkCodec::MakeFromData/MakeFromStream이 AVIF를 읽는다.
//    thread-safe가 아니므로 첫 디코드 전에 한 번 부른다.
SkCodecs::Register(SkAvifDecoder::LibAvif::Decoder());

// 2. 디코더 목록을 넘긴다. 전역 상태를 바꾸지 않는다.
const SkCodecs::Decoder decoders[] = {SkAvifDecoder::LibAvif::Decoder()};
std::unique_ptr<SkCodec> codec = SkCodec::MakeFromData(data, decoders);
```

애니메이션 AVIF는 SkCodec의 여러 프레임 API로 읽힌다 — `getFrameCount()`,
`getFrameInfo()`(프레임마다 `fDuration`), `Options::fFrameIndex`. 3프레임 100 ms
시험 파일이 두 대상에서 프레임 수·시간·색까지 맞았다. 디코드만 넣었다 (인코더 없음).

### 6.4 텍스트 — HarfBuzz와 시스템 ICU

모양 잡기는 HarfBuzz(`SkShapers::HB`), 유니코드 처리(줄 나눔·글자소·bidi·문자 체계)는
SkUnicode의 ICU 갈래, 문단은 SkParagraph다. **ICU는 실행 시점에 플랫폼의 것을 연다**
(`skia_use_runtime_icu`). ICU를 컴파일하지도, 데이터(`icudtl.dat` 수십 MB)를 싣지도
않는다. icu external은 헤더로만 쓴다.

Skia의 runtime 로더는 그대로는 쓸 수 없었다. `libicuuc.so`를 열고 판번이 붙은 이름
(`u_errorName_74`)만 찾는데, Android 앱은 `libicuuc.so`를 열 수 없고(NDK 라이브러리가
아니다), Windows에는 로더 자체가 없었다(`BUILD.gn`이 Android·Linux에만 연다).
`runtime-icu-system` 패치가 이것을 고친다.

| 플랫폼 | 여는 것 | 이름 | 최소 |
| --- | --- | --- | --- |
| Windows | System32의 `icu.dll`, 없으면 `icuuc.dll` | 판번 없음 | `icu.dll`은 Windows 10 1903, `icuuc.dll`은 1703 |
| Android | `libicu.so` (NDK의 ICU4C) | 판번 없음 | **API 31 (Android 12)** |
| Linux | `libicuuc.so` | 판번 붙음 | (Skia 원래의 길) |

- 필요한 함수 29개와 선택 셋을 이름으로 찾는다. 이 기계의 `icu.dll`(ICU 72)에는 서른셋
  모두, NDK r27d의 `libicu.so` 스텁에는 필요한 29개와 `ubrk_clone`이 있다
  (`ubrk_safeClone`·`ubrk_getLocaleByType`은 없다 — 로더는 clone 둘 중 하나면 된다).
  필요한 것이 하나라도 없으면 그 라이브러리를 닫고 다음을 본다.
- **어느 것도 열리지 않으면 `SkUnicodes::ICU::Make()`가 nullptr을 돌려준다.** 소비자는
  그때 primitive shaper로 물러선다 (`SkShapers::Primitive::Factory()`). 복잡한 문자
  체계와 bidi가 빠지고, 글자마다 cmap 글리프 하나가 된다.
- **Android의 `ndk_api`는 26 그대로다.** `libicu.so`를 링크하지 않고 `dlopen`하므로
  minSdk 26에서 실행 파일은 돈다. ICU 모양 잡기는 Android 12 이상에서만 켜지고, 그
  아래에서는 위의 물러서기다. 기기 시험은 Android 12 이상에서만 했다 — 그 아래에서
  nullptr로 물러서는 길은 코드로만 확인했다.

SVG의 `<text>`와 Skottie의 텍스트 레이어는 기본이 primitive shaper다 (svg.lib·
skottie.lib이 HarfBuzz를 참조하지 않게 하려는 것이다 — 그래야 svg만 쓰는 소비자가
텍스트 아카이브 없이 링크된다). HarfBuzz로 모양 잡으려면 소비자가 공장을 넘긴다.

```cpp
#include "modules/skshaper/utils/FactoryHelpers.h"   // 텍스트 정의 다섯이 필요하다
#include "modules/skunicode/include/SkUnicode_icu.h"

sk_sp<SkUnicode> unicode = SkUnicodes::ICU::Make();
sk_sp<SkShapers::Factory> shaping = unicode
        ? sk_make_sp<SkShapers::HarfbuzzFactory>(unicode)
        : SkShapers::Primitive::Factory();
SkSVGDOM::Builder().setFontManager(fonts).setTextShapingFactory(shaping) /* ... */;
skottie::Animation::Builder().setFontManager(fonts).setTextShapingFactory(shaping) /* ... */;
```

이 길을 쓰려고 `skshaper-legacy-split` 패치가 든다. 옛 SkShaper 함수(`SkShaper::Make`
등)가 HarfBuzz·SkUnicode를 부르는데, SVG가 부르는 `MakeFontMgrRunIterator`와 한
오브젝트(`SkShaper.cpp`)에 있어서, SVG만 쓰는 소비자도 그 오브젝트를 끌어오며 텍스트
아카이브를 요구했다. 옛 함수를 다른 파일로 옮겼다. 코드는 그대로다.

#### ICU가 없을 때 — libgrapheme fallback (2026-10-21)

ICU를 열 수 없는 자리(Android 11 이하, Windows 10 1703 이전)에서 primitive로
물러서면 복잡한 문자 체계를 잃는다. `text_fallback` 아카이브
(`skunicode_libgrapheme`)가 그 사이를 메운다. SkUnicode의 libgrapheme 갈래로,
글자소·낱말·줄 나눔은 libgrapheme이, bidi는 ICU의 BiDi 소스 몇 개(컴파일해 담는다,
데이터 없음)가 한다. 모양 잡기는 그대로 HarfBuzz다.

**쓰는 소비자만 고른다.** 아카이브를 더하고 정의 하나(`SK_UNICODE_LIBGRAPHEME_IMPLEMENTATION`)를
더 준 뒤, `FactoryHelpers.h`의 `SkShapers::BestAvailableUnicode()`를 부른다. 헤더 안의
인라인 함수라 소비자의 정의로 컴파일되어 ICU를 먼저, 안 되면 libgrapheme을 돌려준다.

```cpp
#include "modules/skshaper/utils/FactoryHelpers.h"   // 정의 여섯 (text의 다섯 + libgrapheme)

sk_sp<SkUnicode> unicode = SkShapers::BestAvailableUnicode();   // ICU, 없으면 libgrapheme
```

- **fallback을 쓰지 않는 text 소비자는 그대로다.** skshaper 안의 `get_unicode()`도 원래
  libgrapheme을 시도하는데, 그러면 `skshaper.lib`이 `SkUnicodes::Libgrapheme::Make`를
  찾아 모든 text 소비자가 이 아카이브를 링크해야 했다 (실측, LNK2019).
  `separable-libgrapheme` 패치가 그 시도를 뺀다. 옛 SkShaper 함수(`SkShaper::Make` 등)는
  그래서 ICU만 본다 — fallback이 필요하면 위처럼 SkUnicode를 직접 넘긴다.
- **시험하는 길**: 환경 변수 `SKIA_PREP_ICU_DISABLE`(값은 무엇이든)이 있으면 runtime ICU
  로더가 아무것도 열지 않는다 (`runtime-icu-system` 패치). ICU가 있는 기계에서 fallback을
  밟아 보는 손잡이다. 제품에서 쓸 일은 없다.
- **비용**: Windows Release 실행 파일이 text 대비 +525,824 B (libgrapheme 표 + ICU
  BiDi). 아래 표의 시험을 ICU 없이 통과했다 — 아랍어·힌디어·ZWJ·옛한글·RTL 문단 모두
  ICU와 같은 글리프·클러스터 수다.
- `skunicode_icu`와 `skunicode_libgrapheme`에는 `SkUnicode_icu_bidi`가 함께 든다. 둘을
  같이 링크해도 링크가 서고(Windows `link.exe`, Android lld 모두 실측), 같은 소스라 어느
  사본이 쓰여도 같다.

**실측 (2026-10-20, 두 대상 Release·Debug).**

| 시험 | Windows 11 | Android (arm64 실기기, Android 12 이상) |
| --- | --- | --- |
| 아랍어 سلام — RTL, 이어 쓰기(어두형 ≠ 독립형) | 글리프 4, 클러스터 4 | 글리프 3 (lam-alef 합자), 클러스터 3 |
| 힌디어 कि — 모음 기호가 자음 앞으로, 한 클러스터 | 글리프 2, 클러스터 1 | 같다 |
| ZWJ 👩‍💻 | 글리프 1, 클러스터 1 | 같다 |
| ZWJ 가족 👨‍👩‍👧‍👦 | **글리프 4** (글꼴에 합자가 없다) | 글리프 1, 클러스터 1 |
| 옛한글 ᄒᆞᆫ (조합형 자모 셋) | Noto Sans KR로 클러스터 1. **Windows 기본 한글 글꼴로는 3** | 시스템 대체 글꼴로 클러스터 1 |
| SkParagraph RTL 문단, 시작 정렬 | 오른쪽에 붙는다 | 같다 |

판정이 갈린 둘은 **글꼴 데이터의 한계**다. 같은 Segoe UI Emoji에서 👩‍💻·🏳️‍🌈은 한
글리프이므로 HarfBuzz의 ZWJ 경로는 돈다. 맑은 고딕·바탕·굴림·돋움·궁서는 옛한글 자모
글리프는 있어도 조합(ljmo·vjmo·tjmo)이 없다. 그리고 **SkShaper에 기본 글꼴만 주면**
`MakeFontMgrRunIterator`가 대체 글꼴을 글자 단위로 골라, 기본 글꼴에도 있는 ZWJ나
자모가 다른 run으로 떨어져 묶이지 못한다. 글자소 단위로 고르는 SkParagraph는 기본
글꼴에서 시작해도 묶는다. SkShaper를 직접 쓸 때는 그 글자를 가진 글꼴을 준다.

### 6.5 인코더 — 부를 때만 링크된다

- **png**: rust 인코더(`SkPngRustEncoder`)다. 이 commit에 `skia_use_rust_png_encode`가
  있고 r2부터 켜져 있었지만 Windows 아카이브에 빠져 있었다 (5.5). 이제 두 대상 모두
  skia.lib·libskia.a에 있다. 인코더의 rust 쪽은 r2의 rust 아카이브에도 이미 있었다
  (cxx 브리지 심볼 131개가 r2와 r3에서 같다). 빠졌던 것은 C++ 쪽 오브젝트 셋이다.
- **jpeg**: libjpeg-turbo 인코더(`SkJpegEncoder`)다. `skia_use_libjpeg_turbo_encode`도
  r2부터 켜져 있었다.
- webp 인코더(luil이 화면 캡처에 쓴다)는 그대로다.

부르지 않는 소비자의 실행 파일에는 들어오지 않는다 — base의 링크 맵에 인코더 표지가
없고 크기가 r2와 같다. 부르면 아래만큼 는다 (Release).

### 6.6 크기

소비자 실행 파일 (`scripts/probe_features.ps1`, 기존 목록만 링크한 base 대비).
Windows는 MSVC `/O2 /MT`, Android는 NDK clang `-O2`, 둘 다 strip하지 않은 크기다.

| 갈래 | win-x64 Release | android-arm64 Release | win-x64 Debug | android-arm64 Debug |
| --- | ---: | ---: | ---: | ---: |
| base (152 패키지 r3/r2로 링크) | 3,799,552 | 9,052,224 | 18,993,664 | 28,902,064 |
| base (157 r1) | **3,796,992** | **9,128,472** | **19,117,056** | **28,802,960** |
| base (160 r1) | **4,066,304** | 7.4 | **19,496,448** | 7.4 |
| + png 인코드 | +144,896 | +43,264 | +86,016 | +220,968 |
| + jpeg 인코드 | +284,672 | +296,712 | +398,336 | +629,144 |
| + svg | +600,064 | +901,024 | +1,595,392 | +4,113,408 |
| + text | +1,148,928 | +2,208,016 | +2,521,600 | +11,377,152 |
| + text + text_fallback | +1,674,752 | +2,868,264 | +3,283,968 | +12,270,976 |
| + avif | +1,964,032 | +2,398,152 | +3,233,280 | +6,561,672 |
| + skottie | +662,016 | +1,271,200 | +2,154,496 | +6,731,432 |
| + svg + text | +1,704,960 | +2,855,392 | +4,033,536 | +14,717,696 |
| + skottie + text | +1,772,032 | +3,225,352 | +4,591,104 | +17,302,136 |

152와 157의 base 차이는 Skia 코드가 바뀐 몫이다 — 같은 157 안에서는 기능 아카이브를
더해도(libgrapheme까지) base가 한 바이트도 바뀌지 않았다. 아래의 기능마다의 증분은 157 r1의
것이다. 160의 크기와 Windows base가 커진 까닭은 7.4에, mac·iOS의 것은 9.6·10.4에 있다. 152의 기능 패키지(r3/r2)도
그 전 판번(r2/r1)과 base가 바이트까지 같았다. Android의 svg·text·skottie 갈래에는 expat
표지가 보이는데, Android에서 글꼴 관리자(`SkFontMgr_android`)가 `fonts.xml`을 expat으로
읽기 때문이다 — core의 몫이다.

패키지 zip은 판번 표에 있다 (publishing.md 4장). 기능마다 그 아카이브만 따로 압축한
크기는 아래다 (공유하는 skshaper·skresources는 각 기능에 넣어 셌다). 모듈 헤더와 그것이
여는 내부 헤더, NOTICE.json을 합쳐 0.13 MB가 더 든다.

| 기능 | win-x64 Release | win-x64 Debug | android-arm64 Release | android-arm64 Debug |
| --- | ---: | ---: | ---: | ---: |
| svg | 0.2 MB | 4.5 MB | 0.2 MB | 1.7 MB |
| text | 3.0 MB | 27.1 MB | 2.9 MB | 10.1 MB |
| text_fallback | 0.2 MB | 0.7 MB | 0.2 MB | 0.3 MB |
| skottie | 0.5 MB | 10.1 MB | 0.5 MB | 3.8 MB |
| avif | 1.2 MB | 3.8 MB | 1.2 MB | 3.0 MB |

### 6.7 Release 심볼 자산 (win-x64)

`...-release-symbols.zip`은 Release를 `/Z7`로 세운 **같은 코드의 아카이브**다. 기본
zip 대신 받으면 소비자가 `/DEBUG`로 링크할 때 Skia의 심볼이 PDB에 들어간다.
`/DEBUG` 없이 링크한 실행 파일은 기본 Release와 크기까지 같았다 (base·svg·text).
rust 아카이브 둘은 기본 zip과 같은 것(디버그 정보를 걷은 것)이다 — 걷지 않으면
Bazel 출력 경로에 사용자 이름이 실린다 (8.7).

```powershell
scripts\build_skia.ps1 -Configuration Release -RustPng -DebugInfo -OutputSuffix '-sym'
scripts\pack_skia.ps1 -Configuration Release -OutputSuffix '-sym' `
    -Destination build\skia-package-symbols -Archive -ArchiveSuffix '-symbols'
```

비용은 빌드 1분 45초(32코어)와 GN 아카이브 88 MB → 354 MB다. zip 크기는 판번 표에
있다. Android에는 내지 않는다.

### 6.8 고지 — NOTICE.json

`NOTICE.md`는 패키지에 든 모든 것의 고지다. 기능을 옵션으로 빼는 앱이 뺀 기능의
고지까지 싣지 않도록, `NOTICE.json`이 둘을 적는다.

- `libraries`: 아카이브마다 **담긴** 구성요소. `pack_skia.ps1`이 멤버를 하나씩 걸어
  GN 대상 이름(오브젝트 이름의 첫 마디)으로 가른다. 손으로 적지 않는다.
- `features`: 그 기능을 쓸 때 실행 파일에 **들어오는** 구성요소. `features.json`이
  적고, `probe_features.ps1`이 링크 맵의 표지로 확인한다.

둘은 다를 수 있다. Windows의 skia.lib는 expat을 담지만, expat은 SVG의 XML 파서로만
링크되므로 `features.svg`에 붙는다. 앱이 실을 것은 쓰는 기능들의 `features.*.notices`의
합이다 (core는 언제나). 새로 든 고지는 HarfBuzz(Old MIT), ICU(Unicode License V3 —
컴파일한 헤더의 몫), libavif(BSD-2), libgav1(Apache-2.0), libyuv(BSD-3 + 특허 허여),
그리고 Windows의 Expat(MIT)이다. 157 r1에서 libgrapheme(ISC)이 더해졌다 —
`features.text_fallback`에 붙고, 그 아카이브에 컴파일해 담은 ICU BiDi 조각의 몫으로 ICU도
함께 붙는다.

### 6.9 확인하는 법

```powershell
scripts\probe_features.ps1 -PackageRoot build\skia-package -Configuration Release `
    -BaselineRoot <앞 판번의 패키지를 푼 자리>
```

`tools/feature_probe.cpp`를 기능마다 다른 매크로로 컴파일하고, 그 기능의 아카이브만
더해 링크한다. 링크가 서면 목록이 충분한 것이고, 링크 맵에 남은 표지(HarfBuzz·expat·
AVIF·인코더)가 부르지 않은 것이 들어오지 않았음을 말한다. Windows에서는 MSVC로
세워 돌리고, `d3d` 갈래가 Direct3D 12로 그려 되읽는다. Android(WSL, `-Target
android-arm64`)에서는 세우기만 하고 adb로 기기에서 돌린다 — 실행 파일 하나로 돈다
(시험 이미지가 박혀 있다, `tools/make_probe_assets.py`). `-Without <아카이브>`로 하나를
빼고 링크해 정말 필요한지 볼 수 있다.

기존 기능은 두 길로 본다. Windows는 `bench_skia.ps1`로 r2와 맞대어 픽셀이 바이트까지
같고 시간도 같았다 (r2 Release 아카이브를 같은 루트의 `out/skia-ui-release-r2`에 두고
`-Baseline '-r2' -Candidate ''`). Android는 `tools/android_probe.cpp`를 새 패키지의 core
목록으로 링크해 기기에서 넷(래스터·rust png·시스템 글꼴·Vulkan)을 통과했다.

## 7. Skia 버전 갱신

버전 갱신은 기능 변경과 분리한다. 한 변경에서 다음을 함께 갱신한다.

- `third_party/skia` submodule commit
- external submodule commit (Skia의 `DEPS`와 대조)
- `third_party/patches/`의 패치가 여전히 필요하고 적용되는지
- `third_party/skia-args/`의 GN args
- `scripts/verify_skia_root.ps1`의 `$minimum_milestone`
- `scripts/pack_skia.ps1`의 `$package_revisions` — 대상마다 따로 세며, commit이 바뀌면 모두 1로 되돌린다 (5.4)
- `third_party/rust-licenses/<대상>` — crate 목록이 바뀌면 대상마다 다시 뜬다 (8.4)
- `third_party/features.json` — 기능별 아카이브의 이름이 그대로인지. `probe_features.ps1`을
  두 대상·두 구성에서 돌려 확인한다 (6.9)
- `libavif`·`libgav1`·`libyuv`의 핀 — `DEPS`에 없으므로 그쪽 릴리스를 직접 본다 (6.3)
- 모듈 패치 다섯이 여전히 필요한지 — CrabbyAvif가 독립 빌드에서 서게 되거나, 옛 SkShaper
  함수를 옮기거나, runtime ICU 로더가 `libicu.so`·`icu.dll`을 알게 되거나, skshaper가
  libgrapheme을 직접 부르지 않게 되면 그 패치는 빠진다
- 루트 `.gn`의 `default_args`가 새로 켠 것 — 공개 정의를 붙이는 인자가 끼면 소비자 헤더가
  달라진다 (157의 `skia_enable_packed_422_yuv`, 5장)
- rust 아카이브의 중복 걷기(8.5)가 여전히 0을 남기는지 — `pack_skia.ps1`이 남은 강한
  중복의 수를 찍는다

갱신 후에는 configure, 빌드, 전체 CTest, 한국어와 Codicon 렌더링 육안 검증을 모두 수행한다.

### 7.1 실측 — 148 → 152 (2026-09-03)

다음 갱신에서 무엇을 보게 되는지의 본보기로 남긴다. 이 갱신은 **놀랄 만큼 조용했다.**

| 볼 자리 | 실제 |
| --- | --- |
| external commit | 열둘 중 **둘만** 바뀌었다. 기본 구성이 드는 여덟에서는 `spirv-headers` 하나(`6dd7ba99…` → `29981f65…`), text 구성 전용에서는 `icu` 하나(`364118a1…` → `d578f2e8…`)다. 나머지 열은 148과 152의 `DEPS`가 같은 commit을 가리킨다 |
| GN args | 우리가 쓰는 인자 전부가 이름도 기본값도 그대로다. `skia_use_system_*`의 함정도 그대로다 |
| 산출물 | 링크하는 `.lib` 목록이 그대로다 |
| 공개 API | 우리가 쓰는 것(`SkCodec`·`SkEncodedOrigin`·`SkImage`·Ganesh D3D)이 그대로 컴파일된다 |
| 패치 | **하나 없어지고 하나 생겼다.** Direct3D `operator==`는 필요 없어졌고, rust png의 Windows 산출물 이름이 새로 필요하다 (4.2) |

갱신하며 얻은 것은 rust png다 — 148에서는 어떤 길로도 서지 않았다 (5.3).

**`icu`는 그때 핀만 맞추고 빌드하지 않았다.** m152의 `third_party/icu/icu.gni`가
`common/fixedstring.cpp`·`.h`를 새로 요구해 옛 핀으로는 ICU를 소스째 세우는 구성이
깨지기 때문이었다. 지금(6.4)은 ICU를 헤더로만 쓴다.

### 7.2 실측 — 152 → 157 (2026-10-21)

`0873ec164a`(chrome/m152)에서 `b94213a11b`(chrome/m157 머리, 2026-10-13)로 옮겼다. m152
브랜치는 더 고쳐지지 않고, 핀 뒤로도 Ganesh 수정 다섯(flush 실패 처리, 아틀라스 갱신)이
붙어 있었다. 157에는 그것과 1,110 commit이 들어 있다. 이번에는 **Android 쪽이 시끄러웠다.**

| 볼 자리 | 실제 |
| --- | --- |
| external commit | 쓰는 열여섯 중 `spirv-headers` 하나만 바뀌었다 (`29981f65…` → `86f980c7…`) |
| GN args | 우리 인자는 그대로다. 그런데 **루트 `.gn`이 `skia_enable_packed_422_yuv`를 새로 켠다** — 공개 정의가 붙어 `SkYUVAInfo`가 달라지므로 끈다 (5장). `verify_skia_root.ps1`이 막는다 |
| 산출물 | 링크하는 목록이 그대로다 |
| 공개 API | luil이 쓰는 것 중 `GrDirectContext::flush`의 반환형이 `FlushResult`로 바뀌었다 (155). `GrSemaphoresSubmitted`로의 임시 암시 변환이 있어 그대로 컴파일되지만, 그 값의 뜻이 "semaphore를 냈는가"에서 "flush가 성공했는가"로 바뀐다 |
| 패치 | 밀번만 바꿔 일곱이 그대로 붙었고, 모듈 넷은 157의 원본으로 다시 떴다. **Android에 하나가 새로 든다** (`android-ndk`, 8.4). `android-triples`는 157의 `MODULE.bazel`에 맞춰 다시 떴다 — crate가 그날 날짜로 다시 풀려 판번이 몇 올랐다 (`cc` 1.9.0, `crc32fast` 1.5.3 등) |
| 크기 | 기존 목록만 링크한 base가 Windows Release −2,560 B, Android Release +76,248 B (6.6) |
| 픽셀 | `bench_skia.ps1`로 r3(152)와 맞대어 디코드·축소의 픽셀이 바이트까지 같다 |

함께 들어온 것 셋은 버전과 무관하지만 같은 판번(r1)에 실린다 — rust 아카이브의 중복
걷기(8.5), 같은 빌드를 다시 싸면 같은 zip이 나오는 결정적 패키징(publishing.md),
libgrapheme fallback(6.4).

### 7.3 실측 — 157 분기점 → m157 머리 (2026-11-25)

`b94213a11b`(chrome/m157 분기 직후, 2026-10-13)에서 `174579d74e`(chrome/m157 머리,
2026-11-18)로 옮겼다. 밀번이 같은 브랜치 안의 이동이라 **가장 조용한 갱신이다.** 사이에
든 것은 체리픽 38개이고, 대부분이 메모리 안전·견고성 수정이다 — CPU 래스터
(`RunBasedAdditiveBlitter`·AAA heap overflow, `SkRgnBuilder` OOB write), 글리프(SDF의 정수
overflow, `SkScalerContext` 경계), SkSL(잘못된 형 거절, RP 슬롯 overflow), Ganesh(Vulkan
device lost·`vkWaitForFences`, 서브셋 clamp, `GrResourceCache`). Graphite 쪽 열 남짓은 우리가
끄고 있어 상관없다.

| 볼 자리 | 실제 |
| --- | --- |
| external commit | 그대로다 — `DEPS`가 바뀌지 않았다 |
| GN args·`.gn` | 그대로다. `BUILD.gn`·`gn/`에서 바뀐 것은 테스트 목록 세 줄뿐이다 |
| 공개 API | `include/`와 `modules/*/include/`가 바이트까지 같다 |
| 패치 | 열셋 모두 그대로 붙는다. `MODULE.bazel*`이 그대로라 crate와 rust 고지도 그대로다 |
| rust 아카이브 | 걷는 수가 같다 (Release 586개, 남는 것은 weak `___clang_call_terminate` 하나, 9.5) |
| 크기 | 기존 목록만 링크한 base가 mac·시뮬레이터 Release +136 B, 기기 Release +152 B |
| probe | mac Release·Debug, 시뮬레이터 Release·Debug에서 열한 갈래 모두 `passed`, 기기는 `built` |

판번은 이름의 commit이 바뀌므로 다시 r1이다 (`skia-prep-174579d74ec7-r1-*`).

**이 갱신은 macOS·iOS 세 대상에서만 세워 확인했다.** `win-x64`·`android-arm64`는 각자의
호스트에서 다시 세워야 하고, 그때까지 그 둘의 발행 자산은 `b94213a11b3a-r1`이다. 픽셀을 바이트까지
맞대는 `bench_skia.ps1`은 MSVC 소비자를 쓰므로 Windows에서 다시 세울 때 함께 돌린다.

### 7.4 실측 — m157 머리 → m160 (2026-12-22)

`174579d74e`(chrome/m157)에서 `55ad93ee3c`(chrome/m160 머리, 2026-12-18)로 옮겼다. m157
브랜치는 2026-12-15에 지원이 끝났다. 160을 고른 것은 Extended Stable이라 체리픽이 가장 오래
들어오는 브랜치이기 때문이다. m157 브랜치에 없던 815 commit이 들어온다 — Ganesh의 메모리
안전 수정(`PathInnerTriangulateOp` use-after-free, SW clip mask OOB read,
`GrBufferAllocPool` overflow)과 SkParagraph 수정이 여럿이다. 이번에는 **AVIF가 시끄러웠다.**

| 볼 자리 | 실제 |
| --- | --- |
| external commit | `freetype`(→ `d68990db`)과 `spirv-headers`(→ `f6f78c71`) 둘이 바뀌었다. `libavif`·`libgav1`·`libyuv`는 `DEPS`에서 사라져 옛 핀을 그대로 둔다 (2장) |
| GN args·`.gn` | 루트 `.gn`은 그대로다. `skia_use_libavif`가 없어져 args에서 뺐고, 대신 `skia_use_crabbyavif`가 켜지지 않았는지 `verify_skia_root.ps1`이 본다 |
| 산출물 | 링크하는 목록이 그대로다 |
| 공개 API | `SkSpan` 오버로드와 `kBGR_888x_SkColorType` 등이 더해졌다. luil이 고치지 않고 컴파일된다 (아래) |
| 동작 | **Ganesh의 flush가 실패하면 `GrDirectContext`가 abandon된다.** 소비자는 flush 뒤에 결과나 `abandoned()`를 보고 컨텍스트를 다시 만들어야 한다. 그리고 **`SkGraphics::Init()`이 첫 호출이 아니면 SIMD 경로가 켜지지 않는다** (아래) |
| 패치 | 열셋 그대로다. 열은 내용을 고치지 않고 붙는다. `separable-avif`는 지워진 코덱까지 되살리도록 새로 떴고 (6.3), lock을 담는 `android-triples`·`ios`는 crate를 다시 풀어 떴다 (8.4, 10.3) |
| 도구사슬 | Bazel이 받는 mac clang이 22에서 24로 올랐다 (9.4). Android의 rust 쪽은 여전히 NDK r27d다 |
| rust 아카이브 | 걷는 수가 같다 (Release: mac·iOS 586개, Android 650개, Windows 490개. 강한 중복은 mac·iOS 1, Android 0이고, Windows에 남는 158은 `link.exe`가 접는 COMDAT이다, 8.5) |
| 크기 | 기존 목록만 링크한 base Release가 mac +25,064 B, iOS 기기 +8,304 B, 시뮬레이터 +24,872 B, Android +99,472 B, **Windows +268,800 B** (아래) |
| 픽셀 | Windows에서 157 r1과 맞대어 디코드·축소·색 변환 일곱 장이 Release·Debug 모두 바이트까지 같다. 시간도 ±8 % 안이다 |
| probe | mac·시뮬레이터는 Release·Debug의 열한 갈래가 `passed`. iOS 기기용은 iPad Pro(A12X)에서 열한 갈래가 Release·Debug 모두 통과했다 (10.4). Android는 에뮬레이터와 실기기(Galaxy S22 Ultra)에서 기능 probe와 `android_probe`가 Release·Debug 모두 통과했다. Windows는 Release·Debug·심볼 패키지에서 열한 갈래(Direct3D 12 포함)가 모두 `passed` |
| luil | mac 패키지로 두 구성이 경고 없이 빌드됐다. CTest 2,290개에서 Release 8개·Debug 10개가 실패했는데, 두 구성을 한꺼번에 돌린 실행이었고 겹치지 않게 다시 돌리면 모두 통과했다 |

rust 고지 사본에서 crate 말고 Rust 표준 라이브러리의 고지도 바뀌었다 (Android·iOS). 전에는
`rust_host_tools` 저장소의 것이었고, 지금은 빌드가 쓰는 rustc 1.89.0의 도구사슬 저장소에서 뜬
것이라 mac과 같은 파일이다. Windows도 같은 파일이 됐다 — rules_rust가 Windows에서는 도구사슬
저장소의 이름을 `rw-<해시>_tools`로 줄여, 이름으로 고르던 스크립트가 rustc 1.86.0인
`rust_host_tools`의 고지를 뜨고 있었다. 아카이브의 표준 라이브러리는 1.89.0의 것이다. 이제 두
스크립트가 도구사슬 저장소를 먼저 고르고, `refresh_rust_licenses.ps1`이 그 rustc의 판번을 찍는다.

판번은 이름의 commit이 바뀌므로 다시 r1이다 (`skia-prep-55ad93ee3cf7-r1-*`).

**`SkGraphics::Init()`은 Skia를 쓰기 전에 가장 먼저 부른다.** 160에서 이 함수는 전역 `SkContext`를
만들 뿐이고 (`8436d0ace8`), CPU에 맞는 SIMD 경로(`SkOpts::Init()`)는 **그 컨텍스트를 처음 만든 호출이
`SkGraphics::Init()`일 때만** 켜진다. 글자를 그리거나 `SkGraphics`의 캐시 함수를 부르는 것이 먼저면
전역 컨텍스트가 SIMD 없이 만들어지고, 나중에 `Init()`을 불러도 바뀌지 않는다. Windows에서 잰
래스터 파이프라인의 폭(highp/lowp)이다.

| 순서 | 157 r1 | 160 r1 |
| --- | --- | --- |
| `Init()`을 먼저 | 8/16 | 8/16 |
| 그리기·글자 → `Init()` | 8/16 | **4/8** |
| 부르지 않음 | 4/8 | 4/8 |

**Windows의 base가 커진 것도 같은 변경 때문이다.** 캐시를 쓰는 코드가 모두 `SkContext`를 거치고
그것이 `SkOpts::Init()`을 참조하므로, `Init()`을 부르지 않는 실행 파일에도 AVX2·AVX-512
갈래(`SkOpts_ml3`·`SkOpts_ml4`)가 링크된다 — 링크될 뿐 켜지지는 않는다. 기능 probe의 base가 그런
실행 파일이라 +268,800 B이고, 이미 부르던 `skia_probe`는 +16,896 B다. arm64 대상에는 그 갈래가 없다.

`win-x64`는 같은 날 Windows에서 세웠다 (clang-cl 19.1.5, MSVC 14.44.35207, Windows SDK 10.0.26100.0
— 157 r1과 같다). 패치 일곱이 그대로 붙었다. Windows 갈래는 crate lock을 패치로 고정하지 않아
Bazel이 세운 날 다시 푼다. 그래서 crate 여섯의 판번이 올랐고 (`cc` 1.15.0, `flate2` 1.1.11 등)
고지 사본도 그에 맞춰 떴다. **luil은 Windows 패키지로 아직 세워 보지 않았다** — 위 표의 luil은
mac의 것이다.

## 8. Android 대상 (2026-10-02)

`-Target android-arm64`가 Android용 패키지를 세운다. 발행하는 갈래는 Windows와 같은
rust png다. 이 장의 실측은 WSL2 Ubuntu 24.04, NDK r27d에서 했고, 처음은 Skia
152(`0873ec164a`), 157(`b94213a11b`)에서 다시 확인했다. 결과물이 arm64 실기기에서 돈다
(8.6). **Apple Silicon Mac에서도 선다** (2026-11-25, 157 `174579d74e`, 8.8).

### 8.1 왜 Linux나 Mac에서 세우는가

rust png 코덱은 Bazel로 서는데, Skia의 Bazel NDK 도구사슬
(`toolchain/BUILD.bazel`의 `linux_amd64_ndk_arm64_toolchain`)은 실행 환경이
`linux x86_64`로 묶여 있다. 그래서 이 대상은 **Windows에서 세울 수 없다.** WSL2면
된다. `android-ndk` 패치(8.4)가 같은 도구사슬을 macOS arm64 실행 환경에도 등록해
Apple Silicon Mac에서도 선다. 스크립트는 같은 PowerShell 스크립트를 그 호스트의 `pwsh`로
돌린다 — `build_skia.ps1`이 호스트를 보고 맞지 않으면(Windows) 시작 전에 멈춘다.

Skia 본체(GN 쪽)는 Windows 호스트의 NDK로도 선다 (`gn/BUILDCONFIG.gn`이
`host_os == "win"`을 안다). 막히는 것은 rust 쪽 하나다.

### 8.2 준비 (WSL)

소스와 Bazel 캐시는 **Linux 파일 시스템(`~/`)에 둔다.** `/mnt/e`를 거치면 Bazel이
느리고 symlink가 어긋난다. Bazel 캐시는 이 대상에서도 14 GB까지 자란다.

| 항목 | 비고 |
| --- | --- |
| `unzip`·`zip`·`build-essential` | apt. Bazel의 bootstrap이 쓴다 |
| `pwsh` | 7 이상. Microsoft의 apt 저장소에서 받는다 |
| `bazelisk` | `bazelisk-linux-amd64`를 `~/bin/bazelisk`로. 스크립트가 그 자리를 직접 본다 |
| NDK r27d | `android-ndk-r27d-linux.zip`을 `~/ndk`에 푼다. Skia CI가 쓰는 판번이다 |
| `gn`·`ninja` | Skia의 `bin/fetch-gn`·`bin/fetch-ninja`가 Linux판을 받는다. ninja는 Skia가 고정한 1.12.1이다 |

NDK를 찾는 순서는 `-NdkPath`, `ANDROID_NDK_HOME`, `ANDROID_NDK_ROOT`,
`third_party/skia-tools/ndk`, Android SDK의 `ndk/27.3.13750724`(`ANDROID_HOME`,
`ANDROID_SDK_ROOT`, 그리고 Linux는 `~/Android/Sdk`, Mac은 `~/Library/Android/sdk`),
`~/ndk/android-ndk-r27d`다. SDK 아래에서는 판번 이름의 디렉터리 하나만 본다 — 다른 판번을
조용히 고르지 않는다. 그 밖의 자리에서 r27이 아니면 경고만 한다. Mac은 8.8에 따로 적는다.

submodule은 Windows의 셋(D3D12MA·SPIRV 둘) 대신 앞의 셋을 받는다. 셋은 DEPS의
commit에 고정한 GitHub 원본이다. 뒤의 것은 기능별 아카이브(6장)의 것으로 Windows와 같다.
`unicodetools`는 2장처럼 UCD 디렉터리만 받는다.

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
git submodule update --init third_party/skia-externals/harfbuzz
git submodule update --init third_party/skia-externals/icu
git submodule update --init third_party/skia-externals/libavif
git submodule update --init third_party/skia-externals/libgav1
git submodule update --init third_party/skia-externals/libyuv
git submodule update --init third_party/skia-externals/libgrapheme
```

WSL 클론의 submodule이 `/mnt/e`의 체크아웃을 가리키게 해 두었다면, 새 git은 로컬 경로
전송을 막는다 (`fatal: transport 'file' not allowed`). 전역 설정을 바꾸지 않고 그
명령에만 허용한다: `git -c protocol.file.allow=always submodule update --init …`.

`libpng`·`zlib`은 **rust 갈래여도 필요하다.** freetype이 컬러 이모지 때문에 libpng을,
libpng이 zlib을 끌어온다 (`third_party/freetype2/BUILD.gn`). 코덱이 아니라 freetype의
의존으로서 들어간다.

### 8.3 빌드·검증·패키징

```bash
pwsh scripts/build_skia.ps1 -Target android-arm64 -Configuration Release -RustPng
pwsh scripts/build_skia.ps1 -Target android-arm64 -Configuration Debug   -RustPng
pwsh scripts/verify_skia_root.ps1 -Target android-arm64
pwsh scripts/pack_skia.ps1 -Target android-arm64 -Configuration Release -Archive
pwsh scripts/pack_skia.ps1 -Target android-arm64 -Configuration Debug -Destination build/skia-package-debug -Archive
```

산출 자리는 `out/skia-ui-android-arm64-{구성}`이다. 패키지 안에서는 Windows와 같은
`out/skia-ui-{구성}`으로 놓인다 — 소비자가 읽는 경로가 그것이다.

깨끗한 상태 — 패치가 걸리지 않은 Skia 트리, 빈 산출 디렉터리, external을 걷어 내고
submodule로 다시 받은 저장소 — 에서 이 다섯 줄이 패치를 걸고, external을 symlink로
놓고, 두 구성을 세우고, 검증하고, 압축하는 데 88초였다 (32코어, Bazel 캐시가 데워진
상태). Bazel 캐시가 비어 있으면 첫 빌드가 도구사슬과 crate를 받느라 몇 분 더 든다.
그 실행은 8.7의 조치보다 앞선 것이고, 아래 크기는 조치 뒤에 다시 세우고 다시 싸서 잰
것이다.

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `...-r1-android-arm64-release.zip` | 16.3 MB | 54 MB |
| `...-r1-android-arm64-debug.zip` | 48.1 MB | 225 MB |
| `...-r2-android-arm64-release.zip` (기능별 아카이브를 더한 판번) | 21.3 MB | 71 MB |
| `...-r2-android-arm64-debug.zip` | 66.9 MB | 327 MB |
| `skia-prep-55ad93ee3cf7-r1-android-arm64-release.zip` (Skia 160, Mac에서) | 18.6 MB | 60.0 MB |
| `skia-prep-55ad93ee3cf7-r1-android-arm64-debug.zip` | 57.9 MB | 280.6 MB |
| `skia-prep-b94213a11b3a-r1-android-arm64-release.zip` (Skia 157) | 18.5 MB | 59.8 MB |
| `skia-prep-b94213a11b3a-r1-android-arm64-debug.zip` | 57.2 MB | 276.7 MB |

r2의 두 구성 빌드는 각각 39초였다 (32코어, Bazel 캐시가 데워진 상태). 157 r1이 r2보다
작은 것은 rust 아카이브의 중복을 걷었기 때문이다 (8.5).

rust 아카이브(`librust_png_ffi_rs.a`)가 크기의 대부분이다. 빌드 자리에서는 Release
196 MB인데 대부분이 디버그 정보라, 걷어 내고 실으면 줄어든다 (8.7).

`verify_skia_root.ps1`이 Android에서 따로 보는 것은 **아카이브의 CPU**다. ar member를
하나씩 걸어 ELF의 `e_machine`을 센다. `libskia.a`는 GN이 NDK로 세우므로 언제나
맞고, 어긋날 수 있는 것은 rust 아카이브다 — 8.4의 플랫폼 패치가 빠지면 그것만
조용히 x86_64로 서고, 소비자의 링크에서야 드러난다.

### 8.4 Windows와 다른 것

**args**는 `skia-ui-android-arm64-{release,debug}.gn`이다. 계약은 같다
(`is_trivial_abi = false`, partition_alloc 끔, 코덱 구성). 다른 것은 아래다.

| | Windows | Android |
| --- | --- | --- |
| GPU | Direct3D | Vulkan (Ganesh) |
| 글꼴 | DirectWrite | freetype + expat (`SkFontMgr_android`가 `/system/etc/fonts.xml`을 읽는다) |
| 컴파일러 | clang-cl, `clang_win` | NDK r27d의 clang, `ndk` |
| 하한 | — | `ndk_api = 26` (Android 8.0). 소비자의 minSdkVersion 하한이다 |
| 텍스트의 ICU | System32의 `icu.dll` (Windows 10 1903+) | NDK의 `libicu.so` (**Android 12, API 31+**). `dlopen`하므로 `ndk_api`는 그대로다 (6.4) |

`skia_use_perfetto`·`skia_use_ndk_images`는 기본값이 `is_android`라 저절로 켜지므로
끈다. 뒤엣것은 `ndk_api >= 30`에서 png·jpeg 디코드를 플랫폼 코덱으로 바꾼다.

**패치**도 대상마다 다르다 — Android는 셋이고, 이 순서로 건다. Windows의 둘과 섞지 않는다.
Mac에서 세우면 9장의 `rust-mac-toolchain`이 하나 더 든다 (8.8).

```bash
git -C third_party/skia apply ../patches/skia-160-bazel-rust-android-ndk.patch
git -C third_party/skia apply ../patches/skia-160-bazel-rust-android-triples.patch
git -C third_party/skia apply ../patches/skia-160-bazel-rust-android-platform.patch
git -C third_party/skia apply ../patches/skia-160-bazel-rust-mac-toolchain.patch   # Mac에서만
```

- `android-ndk` (157) — Skia의 Bazel은 rust 쪽 C++를 자기가 받는 NDK **r21e**로
  컴파일한다. 157에서 `//rust/common:ffi_utils`가 `//:core`를 끌어오는데, `src/core`
  36개 파일이 C++20 라이브러리(`std::to_array` 등)를 써서 r21e의 libc++(LLVM 9)에서
  깨진다. 이 패치가 Bazel 도구사슬을 GN과 **같은 NDK r27d**로 돌린다.
  `build_skia.ps1`이 환경 변수 `SKIA_PREP_ANDROID_NDK`로 경로를 넘기고, 저장소 규칙이
  그것을 symlink한다. 확장이 `reproducible = True`라 lock에 경로가 실리지 않는다. r27
  배치에 맞춰 sysroot·libc++·clang 18·`llvm-*` 도구로 고치고, API는 패키지의
  `ndk_api`(26)로 둔다 (전에는 29). **호스트를 가리지 않는다** (157 `174579d74e`부터):
  NDK의 LLVM prebuilt는 호스트 이름을 다는데(`linux-x86_64`, `darwin-x86_64`), 저장소 규칙이
  그 호스트의 것을 `toolchains/llvm/prebuilt/host`로 걸어 도구사슬 파일과 trampoline
  (`clang.sh` 포함)이 한 경로를 본다. 같은 `cc_toolchain`을 macOS arm64 실행 환경으로
  등록하는 `mac_arm64_ndk_arm64_toolchain`도 이 패치가 더한다.
- `android-triples` — `MODULE.bazel`의 두 목록(Rust 표준 라이브러리의 대상, crate의
  지원 플랫폼)에 `aarch64-linux-android`가 없다. 뒤엣것이 없으면 crate_universe가
  `cxx`부터 모든 crate를 incompatible로 표시해 분석에서 멈춘다.
- `android-platform` — GN이 Bazel에 `--platforms`를 mac에만 넘긴다. Android도
  넘기게 한다. arm64만 다룬다.

**crate 판번이 Windows와 다르다.** crate 확장의 입력이 바뀌면 lock에 적힌 결과가
무효가 되고, Bazel이 고정되지 않은 전이 crate를 그날의 crates.io로 다시 푼다
(2026-10-02: crate 저장소 158 → 161, `cc` 1.4.4 → 1.5.1 등. 160에서는 2026-12-22에 다시 풀어
`cc` 1.15.0, `crc32fast` 1.5.6 등이 iOS와 같은 판번으로 섰다). 그래서
`android-triples` 패치가 **`MODULE.bazel.lock`째** 담는다 — 다시 세워도 같은
crate가 선다. lock에서 달라진 것은 crate 확장의 항목 하나뿐이다. crate 고지 사본도
대상마다 따로다 (`third_party/rust-licenses/<대상>`).

**NDK는 하나다** (157 r1부터). 152의 패키지(r1·r2)는 rust 쪽 C++ 브리지(`cxx`)가 r21e로,
나머지가 r27d로 컴파일되어 두 NDK가 섞여 있었다. `android-ndk` 패치 뒤로는 rust
아카이브에서 r21e libc++ 오브젝트가 사라지고 모두 r27d다. `toolchain.json`의
`ndk_revision`과 `rust_bridge_ndk_revision`이 같은 값(27.3.13750724)을 적는다.

### 8.5 소비자가 지킬 것

1. **`-Wl,--allow-multiple-definition`은 157 r1부터 들지 않는다.** Bazel의
   `rust_static_library`는 의존하는 Skia C++ 오브젝트까지 아카이브에 담는다 (157에서
   C/C++ 650개). 같은 정의가 `libskia.a`에 있어 152의 패키지는 그 플래그가 필요했고,
   어느 사본이 쓰일지가 링크 순서에 달려 있었다. 이제 `pack_skia.ps1`이 실을 때 그
   멤버를 걷는다 (`Get-RedundantRustMembers`). **기호표로만** 판정한다.
   - rust 코드(`*.rcgu.o`)와 오브젝트가 아닌 멤버는 남긴다.
   - C/C++ 멤버는, 그것만 정의하는 전역 기호를 남는 멤버나 다른 아카이브의 누구도
     찾지 않으면 뺀다. "다른 곳"은 패키지의 다른 아카이브와, Android에서는 소비자가
     늘 링크하는 NDK의 libc++·libc++abi·compiler-rt builtins다.
   - 남는 멤버가 찾는 기호를 뺀 멤버만 가지면 되살린다 (고정점).

   Android는 650개를 빼고 남는 강한 중복이 0이다. rust 아카이브(Release)가 26.2 MB에서
   13.6 MB로, 패키지가 72.9 MB에서 58.8 MB로 줄었다(libgrapheme을 더해 지금은 59.8 MB).
   Windows도 490개를 빼고(남는 "중복"은 `link.exe`가 접는 COMDAT이다) 25.6 MB에서
   10.2 MB가 된다. 순서는 여전히 core(rust 둘 제외) → 기능 → rust 둘을 권한다 (6.2) —
   152의 패키지와 같은 명령줄로 링크되게 하려는 것이다. 옛 패키지는 그 플래그가 계속
   필요하다.
2. **`-landroid -llog`를 링크한다.** 앞엣것은 `AHardwareBuffer`(Vulkan), 뒤엣것은
   Skia의 로그다. 빼면 링크가 깨진다. 그 밖에 요구하는 시스템 라이브러리는
   `libm`·`libdl`·`libc`뿐이다. 기능별 아카이브는 새 시스템 라이브러리를 요구하지
   않는다 — 텍스트의 ICU는 `dlopen`으로 연다.
3. **Vulkan 메모리 할당기를 직접 넘긴다.** M152·M157의 `GrVkGpu`는 그것을 스스로 만들지
   않는다. 만드는 함수 `skgpu::VulkanMemoryAllocators::Make`는 내부 헤더
   (`src/gpu/vk/vulkanmemoryallocator/VulkanMemoryAllocatorPriv.h`)에만 선언돼 있어
   패키지에 없다. 심볼은 `libskia.a`에 있으므로 선언을 소비자가 들고 있는다
   (`tools/android_probe.cpp`가 그렇게 한다).
4. **Vulkan 헤더는 NDK의 것으로 충분하다.** Skia 자신은 내부 헤더(VK_HEADER_VERSION
   347)로 섰지만, 그것을 여는 `SK_USE_INTERNAL_VULKAN_HEADERS`는 Skia의 컴파일에만
   붙는다. 소비자는 NDK r27d의 헤더(275)로 경고 없이 선다. 패키지는
   `include/third_party/`를 싣지 않는다.
5. **FreeType을 제품 문서에 밝힌다.** freetype은 FTL과 GPLv2 중 하나를 고르는
   이중 라이선스이고 이 패키지는 FTL을 고른다. FTL의 그 조항이 앱을 내는 쪽으로
   넘어간다. 권하는 문구는 `NOTICE.md` 머리에 있다.

### 8.6 기기에서 확인한다

링크가 서는 것은 심볼이 맞는다는 것까지다. `tools/android_probe.cpp`가 기기 위에서
소비자의 길 넷을 밟는다 — CPU 래스터, rust png 왕복, 시스템 글꼴, 화면 없는
Vulkan. 세우는 명령은 그 파일 머리에 있다. 앱(APK)도 화면도 필요 없다.

```powershell
adb push android_probe_release /data/local/tmp/
adb shell "chmod 755 /data/local/tmp/android_probe_release && /data/local/tmp/android_probe_release"
```

arm64 실기기(Vulkan 지원)에서 Release·Debug 모두 넷을 통과했다. 어느 기기인지는
적지 않는다.

```text
[OK  ] raster  64x64 blue with a red square
[OK  ] png     206 bytes, round trip is pixel-exact
[OK  ] fonts   <N> families, "Ag" inked <N> px
[OK  ] vulkan  <GPU 이름>: Ganesh drew and read back
android_probe passed
```

빌드 자리의 아카이브로 한 번, **패키지에 실린 아카이브**(디버그 정보를 걷은 것)로 한
번 링크해 둘 다 돌렸다. Debug는 `SkASSERT`가 켜진 구성이라 하나라도 걸리면 거기서
멈춘다. 기기 로그(`logcat`)에도 Skia의 경고가 없었다.

r2에서는 기능 probe(6.9)도 기기에서 돌렸다. `probe_features.ps1 -Target android-arm64`가
세운 열 갈래(base·인코더 둘·svg·text·avif·skottie·겹친 둘·r1로 링크한 base)와, r2
패키지의 core 목록으로 다시 링크한 `android_probe`가 Release·Debug 모두 통과했다.
기기는 Android 12 이상이라 텍스트의 시스템 ICU(`libicu.so`)가 열렸다.

157 r1은 `--allow-multiple-definition` 없이 링크한 열한 갈래(r2의 열에 `text_fallback`)와
`android_probe`가 Release·Debug 모두 통과했다 (24개). `text_fallback`은
`SKIA_PREP_ICU_DISABLE`로 ICU를 끈 채 libgrapheme으로 같은 텍스트 시험을 지났다 —
Android 11 이하에서 밟을 길을 Android 12 이상의 기기에서 흉내 낸 것이다.

`adb`는 Windows 쪽에서 쓴다 (`winget install Google.PlatformTools`). WSL에서 USB를
보려면 usbipd가 더 든다. 시험 파일은 `\\wsl.localhost\<배포판>\...`로 바로 올린다.
Mac에서 세웠다면 SDK의 `platform-tools/adb`를 그대로 쓴다 (8.8).


### 8.7 생산자의 경로를 싣지 않는다

공개 자산이다. 처음 세운 Android 패키지에는 생산자의 홈 디렉터리
(`/home/<사용자>`)가 세 갈래로 실려 있었다. Windows도 Debug에서 같았다 — **발행한
win-x64 r2 Debug 자산에 사용자 이름이 실려 있다** (Release에는 없다). r2는 다시 내지
않고, r3부터 막는다.

| 대상 | 자리 | 무엇이 | 막는 법 |
| --- | --- | --- | --- |
| 둘 다 | `args.gn` | 아래 prefix map의 앞쪽, Android의 `ndk` | `pack_skia.ps1`이 그 경로를 `<skia-prep>`·`<skia>`·`<android-ndk …>`로 바꿔 싣는다 |
| Android | GN이 세운 Debug 아카이브 | DWARF의 컴파일 디렉터리, external 소스, NDK 시스템 헤더 | `build_skia.ps1`이 `-ffile-prefix-map`을 덧붙인다 (저장소 → `skia-prep`, NDK → `android-ndk`) |
| Windows | GN이 세운 Debug `.lib` 열 | `/Z7` CodeView의 저장소 경로 (저장소가 사용자 이름의 폴더 아래에 있다) | `build_skia.ps1`이 `/clang:-ffile-prefix-map`, `-fdebug-compilation-dir=.`, `-gno-codeview-command-line`을 덧붙인다 |
| 둘 다 | Bazel이 세운 rust 아카이브 둘 | 디버그 정보의 Bazel 출력 경로 (`_bazel_<사용자>`) | `pack_skia.ps1`이 디버그 정보를 걷는다. 심볼은 남는다 |

clang-cl에 둘이 더 드는 이유는 이렇다 (clang 19.1.5로 실측).
`S_OBJNAME`이 오브젝트의 절대 경로를 적는데 prefix map은 그것을 바꾸지 않고(드라이브
문자의 대소문자까지 바뀌어 나온다), `LF_BUILDINFO`는 컴파일 명령줄을 통째로 적어
prefix map 인자 자체의 원래 경로가 실린다. 경로는 GN 문자열에 맞게 슬래시로 넘긴다 —
clang은 Windows에서 구분자와 대소문자를 가리지 않고 앞부분을 맞춘다.

**Windows의 rust 아카이브는 통째로 걷을 수 없다.** Rust 표준 라이브러리가 넣는 짧은
import 오브젝트(`bcryptprimitives.dll` 등)를 `llvm-objcopy`가 읽지 못한다. 그래서
멤버로 갈라 COFF 오브젝트만 걷고 원래 순서로 다시 묶는다. 이때 **멤버 이름을 지켜야
한다** — 번호를 붙인 이름으로 묶었더니, 걷지 않고 다시 묶기만 해도 MSVC로 링크한
실행 파일이 시작하자마자 access violation으로 죽었다. 원래 이름으로 묶으면 걷은
것까지 돈다 (`bench_skia.ps1`로 링크하고 실행해 확인, 픽셀도 r2와 바이트까지 같다).
어느 멤버의 이름이 문제인지는 가르지 않았다.

rust 쪽을 빌드 때 고치지 않는 것은, Bazel의 C++과 rustc 양쪽에 경로 대응을 넣어야
하고 그것이 Skia 트리를 더 고치는 일이기 때문이다. 잃는 것은 rust 코덱과 그 아카이브에
함께 담긴 Skia 오브젝트의 디버그 정보다 — 뒤엣것은 링크에서 `libskia.a`·`skia.lib`이
이기므로 원래 쓰이지 않는다.

마지막 그물은 `pack_skia.ps1`의 검사다. 압축하기 전에 패키지의 모든 파일에서 이 기계의
경로 — 홈 디렉터리, `_bazel_<사용자>`, 저장소와 Skia 트리의 경로를 양쪽 구분자로 —
를 **대소문자 없이** 찾고, 하나라도 있으면 압축하지 않고 멈춘다. 처음의 검사는
`%USERPROFILE%` 하나를 대소문자를 가려 찾아, Bazel이 소문자로 적은
`c:\users\<사용자>`와 사용자 이름 폴더 아래의 저장소 경로를 놓쳤다. 지금은 두 대상의
Release·Debug 모두 이 검사를 지나고, 따로 훑어도 사용자 이름이 대소문자 어느 쪽으로도
나오지 않는다.


### 8.8 Mac에서 세운다 (2026-11-25)

Apple Silicon Mac에서도 같은 다섯 줄로 선다. WSL 갈래는 그대로 둔다 — 둘 중 어느 쪽에서
세워도 같은 패치·같은 NDK·같은 lock이다. 실측은 macOS 27.2(arm64, Apple M5 Ultra), NDK
r27d(SDK Manager가 받은 `27.3.13750724`), Skia 157(`174579d74e`)에서 했다.

| 항목 | 비고 |
| --- | --- |
| NDK r27d | Android Studio의 SDK Manager(SDK Tools > NDK, "Show Package Details")에서 `27.3.13750724`를 받는다. `~/Library/Android/sdk/ndk/27.3.13750724`에 놓이고 스크립트가 거기를 찾는다. Mac의 prebuilt는 이름이 `darwin-x86_64`지만 유니버설 바이너리라 arm64에서 그대로 돈다 |
| `adb` | SDK의 `platform-tools`. 기기·에뮬레이터 확인(8.6)에만 든다 |
| 그 밖 | 9.2와 같다 — Xcode(Bazel의 exec 도구를 mac 도구사슬이 세운다), `pwsh`, `bazelisk`, Skia가 받는 `gn`·`ninja` |

JDK는 들지 않는다. 빌드는 NDK의 clang과 Bazel만 쓴다 — `JAVA_HOME`도 시스템 JDK도 없는
Mac에서 섰다. Java가 드는 것은 SDK Manager(Android Studio, `sdkmanager`)뿐이고, Android
Studio에 든 JBR로 충분하다. submodule은 8.2의 목록 그대로다.

```bash
pwsh scripts/build_skia.ps1 -Target android-arm64 -Configuration Release -RustPng
pwsh scripts/build_skia.ps1 -Target android-arm64 -Configuration Debug   -RustPng
pwsh scripts/verify_skia_root.ps1 -Target android-arm64
pwsh scripts/pack_skia.ps1 -Target android-arm64 -Configuration Release -Destination build/skia-package-android-arm64 -Archive
pwsh scripts/pack_skia.ps1 -Target android-arm64 -Configuration Debug -Destination build/skia-package-android-arm64-debug -Archive
pwsh scripts/probe_features.ps1 -Target android-arm64 -PackageRoot build/skia-package-android-arm64 -Configuration Release
pwsh scripts/probe_features.ps1 -Target android-arm64 -PackageRoot build/skia-package-android-arm64-debug -Configuration Debug
```

**`-Destination`을 준다.** 기본 자리 `build/skia-package`는 mac-arm64 패키지의 것이라, 한
Mac에서 둘을 싸면 서로 덮는다 (iOS와 같은 이유).

Linux와 다른 것은 셋이다.

- **패치가 하나 더 든다.** Bazel의 exec 도구(rules_rust의 process_wrapper, Cargo build
  script, proc macro)는 Mac에서 돌아야 하므로 Skia의 mac 도구사슬이 링크하고, 그것이
  현재 Xcode에서 서려면 `rust-mac-toolchain`(9장)이 든다. `build_skia.ps1`이 호스트를 보고
  건다. 산출물(정적 라이브러리)은 링크되지 않으므로 그 링커와 무관하다.
- **`toolchain.json`과 `VERSION.json`이 `ndk_host`를 적는다** (`darwin-x86_64`). 컴파일러는
  Linux와 같은 빌드(`Android (13691557 …) clang version 18.0.4`)다. `pack_skia.ps1`은 이
  값으로 같은 NDK의 `llvm-ar`·`llvm-objcopy`·`llvm-nm`을 고른다 — 값이 없는 옛 기록은
  `linux-x86_64`로 본다.
- **`MODULE.bazel.lock`이 바뀌지 않는다.** NDK 확장은 reproducible이고 crate 확장의 결과는
  `android-triples` 패치에 실린 그대로 쓰여, crate 판번이 Linux와 같다.
  `refresh_rust_licenses.ps1`로 Mac에서 다시 뜬 고지 사본이 WSL에서 뜬 것과 한 줄도 다르지
  않았다 (crate 25개).

결과 (Bazel 캐시가 데워진 뒤, 두 구성 빌드 약 2분):

| 볼 자리 | 실제 |
| --- | --- |
| 검증 | `verify_skia_root.ps1` 통과. 아카이브가 모두 AArch64, NDK와 rust 브리지 NDK가 모두 r27d |
| rust 아카이브 | 650개를 걷고 강한 중복 0 — Linux와 같은 수다 (8.5) |
| 생산자 경로 | 없음 (`pack_skia.ps1`의 검사, Release·Debug) |
| 자산 | `skia-prep-174579d74ec7-r1-android-arm64-release.zip` 18.5 MB(푼 뒤 59.8 MB), `-debug.zip` 57.2 MB(276.9 MB) |
| 실행 파일 크기 | base Release 9,130,432 B, Debug 28,814,992 B. WSL에서 세운 157 r1(`b94213a11b`)보다 +1,960 B, +12,032 B이고 기능마다의 증분도 수백 B 안이다. commit이 함께 바뀌어(7.3) 호스트의 몫만 떼어 내지는 못했다 |
| 기기 | 에뮬레이터(arm64 AVD, Android 17·API 37)에서 기능 probe 열 갈래와 `android_probe` 넷이 Release·Debug 모두 통과했다. `vulkan`은 에뮬레이터의 gfxstream으로 Ganesh를 돌렸다 |

에뮬레이터는 실기기를 갈음하지 않는다 — GPU가 호스트의 것을 거쳐 오고, 글꼴 목록도
이미지마다 다르다 (`NotoColorEmojiLegacy.ttf`·`NotoSerifKhmer-Regular.otf`가 없고
`/product/etc/fonts_customization.xml`이 없다는 디버그 로그가 남았다. Skia의 경고는
없었다). 실기기에서는 157 패키지를 돌리지 않았다 (160은 아래).

**Skia 160(`55ad93ee3c`)도 여기서 세웠다** (2026-12-22, macOS 27.3). 걷는 수(650개, 강한 중복 0)와
검증이 같고, base는 Release 9,229,904 B, Debug 29,504,784 B다. 같은 AVD에서 기능 probe
열 갈래(와 비교하려고 157 패키지로 링크한 base)와 `android_probe`가 Release·Debug 모두
통과했다.

**실기기에서도 통과했다** (2026-12-22, Galaxy S22 Ultra `SM-S908N`, Android 16·API 36). 같은
실행 파일(구성마다 160의 열 갈래와 `android_probe`, 157 패키지의 base)이 Release·Debug 모두 지났다. `vulkan`은 Adreno 730에서 Ganesh로 그리고 되읽었고,
`text`는 시스템 ICU를, `text_fallback`은 libgrapheme을 썼다. Mac에서 세운 패키지를 실기기에서
돌린 것은 이것이 처음이다. `logcat`에는 157 때와 같은 글꼴 목록의 디버그 로그와, `svg`가 일부러
거절시키는 리소스 둘의 `can't render image: load image failed`만 남았다.

**WSL 갈래는 이번에 다시 세우지 않았다.** `android-ndk` 패치가 경로를 `prebuilt/host`로
바꿨으므로 그쪽도 한 번 세워 보아야 확인이 된다.


## 9. macOS 대상 (2026-11-24)

`-Target mac-arm64`가 Apple Silicon Mac용 패키지를 세운다. 발행하는 갈래는 다른 대상과
같은 rust png다. 이 장의 실측은 macOS 27.2(arm64), Xcode 27.2(Apple clang 21), Skia
157(`b94213a11b`)에서 했고, m157 머리(`174579d74e`)와 m160(`55ad93ee3c`, Xcode 27.3)으로 옮기며
다시 세웠다 (7.3, 7.4). 아래 자산과 크기는 160의 것이다. 결과물이 그 Mac에서 기능 probe 열한 갈래를 Release·Debug 모두 통과했다 (9.6).

Intel Mac(`mac-x64`)은 세우지 않는다. macOS 27이 Apple Silicon만 지원하고, Skia의 GN과
Bazel이 x64 갈래를 갖고 있어 뒷날 더하는 길은 열려 있다.

### 9.1 왜 Mac에서 세우는가

GN 쪽은 Xcode의 clang과 macOS SDK로 컴파일하고, rust png의 Bazel mac 도구사슬도 그
기계의 Xcode SDK를 symlink한다 (`toolchain/download_mac_toolchain.bzl`). 그래서 Mac이
든다. `build_skia.ps1`이 호스트를 보고 맞지 않으면 시작 전에 멈춘다. 반대로 Android
대상은 Mac에서 세우지 못한다 (8.1의 이유).

### 9.2 준비

| 항목 | 비고 |
| --- | --- |
| Xcode | Command Line Tools만으로는 안 된다 — Metal과 macOS SDK가 Xcode에 있다. `xcode-select -p`가 Xcode를 가리켜야 한다 |
| `pwsh` | 7 이상 |
| `gn`·`ninja` | Skia의 `bin/fetch-gn`·`bin/fetch-ninja`가 mac-arm64판을 받는다 (Skia 트리 안, Skia의 `.gitignore`가 무시한다). ninja는 Skia가 고정한 1.12.1이다 |
| `bazelisk` | `bazelisk-darwin-arm64`를 `third_party/skia-tools/bazelisk`나 `~/bin/bazelisk`로. `-RustPng`에만 든다 |
| Python 3 | Xcode의 `/usr/bin/python3`이면 된다 |

Bazel 캐시는 `/private/var/tmp/_bazel_<사용자>`에 놓인다. 두 구성을 세운 뒤 2 GB 남짓이다
(Android·Windows보다 작다 — Bazel이 받는 C++ 도구사슬이 clang 하나고, SDK는 Xcode의 것을
symlink한다).

submodule은 Windows의 셋(D3D12MA·SPIRV 둘)도, Android의 셋(VMA·freetype)도 들지 않는다.
GPU(Metal)·글꼴(CoreText)·ICU(libicucore)가 모두 시스템의 것이다.

```bash
git submodule update --init third_party/skia
git submodule update --init third_party/skia-externals/libjpeg-turbo
git submodule update --init third_party/skia-externals/libwebp
git submodule update --init third_party/skia-externals/wuffs
git submodule update --init third_party/skia-externals/expat
git submodule update --init third_party/skia-externals/harfbuzz
git submodule update --init third_party/skia-externals/icu
git submodule update --init third_party/skia-externals/libavif
git submodule update --init third_party/skia-externals/libgav1
git submodule update --init third_party/skia-externals/libyuv
git submodule update --init third_party/skia-externals/libgrapheme
# unicodetools는 2장처럼 UCD 디렉터리만 받는다. libpng·zlib은 libpng 갈래에만 든다
```

### 9.3 빌드·검증·패키징

```bash
pwsh scripts/build_skia.ps1 -Target mac-arm64 -Configuration Release -RustPng
pwsh scripts/build_skia.ps1 -Target mac-arm64 -Configuration Debug   -RustPng
pwsh scripts/verify_skia_root.ps1 -Target mac-arm64
pwsh scripts/pack_skia.ps1 -Target mac-arm64 -Configuration Release -Archive
pwsh scripts/pack_skia.ps1 -Target mac-arm64 -Configuration Debug -Destination build/skia-package-debug -Archive
pwsh scripts/probe_features.ps1 -Target mac-arm64 -PackageRoot build/skia-package -Configuration Release
pwsh scripts/probe_features.ps1 -Target mac-arm64 -PackageRoot build/skia-package-debug -Configuration Debug
```

산출 자리는 `out/skia-ui-mac-arm64-{구성}`이고, 패키지 안에서는 다른 대상과 같은
`out/skia-ui-{구성}`이다.

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `skia-prep-55ad93ee3cf7-r1-mac-arm64-release.zip` | 11.6 MB | 32.7 MB |
| `skia-prep-55ad93ee3cf7-r1-mac-arm64-debug.zip` | 181.6 MB | 717.9 MB |

Debug가 큰 것은 Mach-O의 DWARF가 압축되지 않기 때문이다 (`libskia.a` 401 MB,
`libharfbuzz.a` 148 MB). Apple의 ld는 압축된 디버그 섹션을 받지 않아 `-gz`를 쓸 수 없다.

`verify_skia_root.ps1`이 mac에서 따로 보는 것은 **아카이브의 CPU와 배포 하한**이다. ar
member를 하나씩 걸어 Mach-O의 `cputype`과 `LC_BUILD_VERSION`의 `minos`를 읽는다.
`libskia.a`와 rust 아카이브 둘이 모두 arm64이고 하한이 `toolchain.json`의
`macos_deployment_target`(11.0) 이하여야 통과한다.

같은 빌드를 다시 싸면 같은 zip이 나온다 (Release로 두 번 싸서 SHA-256이 같았다).
rust 아카이브를 고치는 Xcode의 `ar`·`ranlib`가 지금 시각을 적으므로 `pack_skia.ps1`이
`ZERO_AR_DATE=1`을 주고 부른다.

### 9.4 다른 대상과 다른 것

**args**는 `skia-ui-mac-arm64-{release,debug}.gn`이다. 계약은 같다 (`is_trivial_abi = false`,
partition_alloc 끔, 코덱·기능 구성).

| | Windows | Android | macOS |
| --- | --- | --- | --- |
| GPU | Direct3D | Vulkan | **Metal** (Ganesh) |
| 글꼴 | DirectWrite | freetype + expat | **CoreText** (`SkFontMgr_New_CoreText`) |
| 컴파일러 | clang-cl, `clang_win` | NDK r27d의 clang, `ndk` | **Xcode의 Apple clang** (PATH의 `clang`; 넘길 경로가 없다) |
| 하한 | — | `ndk_api = 26` | **macOS 11** (Skia의 GN이 정한다, 아래) |
| 텍스트의 ICU | `icu.dll` | `libicu.so` (API 31+) | **`/usr/lib/libicucore.A.dylib`** (모든 macOS) |
| `libskia.a`의 모양 | 완전한 정적 라이브러리 (expat·코덱을 담는다) | 따로 된 `libexpat.a`를 core가 링크한다 | Windows와 같다 — `libexpat.a`를 싣지 않는다 |

`skia_use_perfetto`(기본값이 `is_mac`)와 `skia_use_gl`(기본값 true)을 끈다.
`skia_use_fonthost_mac`은 기본값이 이미 true지만 args에 적는다 — `verify_skia_root.ps1`이
그 줄을 찾는다.

**배포 하한은 macOS 11이다.** args가 정하지 않는다. Skia의 GN이 mac arm64에
`-target arm64-apple-macos11`을 스스로 붙이고(`gn/skia/BUILD.gn`), 그것이
`-mmacosx-version-min`을 덮어쓴다 (처음에 12를 주었다가 `overriding` 경고로 알았다).
rustc의 `aarch64-apple-darwin` 기본도 11이다. 어긋났던 것은 Bazel C++ 도구사슬의
`--target=arm64-apple-macos12` 하나라 패치가 11로 맞춘다 (아래). `build_skia.ps1`은 그 값을
GN이 만든 `obj/core.ninja`에서 읽어 `toolchain.json`에 적는다.

**패치**는 공통 다섯에 rust 갈래의 하나가 더해진다.

- `runtime-icu-system`(공통) — macOS의 `libicucore.A.dylib`도 연다 (10장에서 iOS도 더했다). 이름에 판번이 없어
  Android·Windows와 같은 길이다. macOS 27.2에서 필요한 함수 30개와 선택 셋이 모두
  찾아진다. 처음에는 mac 몫을 따로 된 패치로 그 위에 겹쳐 걸었는데, "이미 걸렸는가"
  판정(`git apply --reverse --check`)이 아래 패치를 걸리지 않은 것으로 보아 두 번째
  실행에서 멈췄다. 그래서 한 패치에 합쳤다. Windows·Android의 코드는 `#if`로 갈려 그대로다.
  **옛 패치가 걸린 Skia 트리**(이 변경 전에 Windows·WSL에서 세운 것)는 새 패치를 "걸리지 않은
  것"으로 보고 다시 걸다 멈춘다. 그 트리는 한 번 되돌린다:
  `git -C third_party/skia checkout -- .` 와 `modules/skshaper/src/SkShaper_legacy.cpp` 삭제.
- `bazel-rust-mac-toolchain`(rust) — `toolchain/mac_toolchain_config.bzl`의 두 줄.
  - **링크를 Xcode의 `ld`로 한다.** Skia 157의 Bazel mac 도구사슬은 스스로 받은 clang 22와
    `ld64.lld`로 링크했는데, lld 22가 macOS 27 SDK의 TAPI 파일을 읽지 못한다
    (`libSystem.tbd: unknown architecture arm64e.x1-macos`). 그래서 첫 exec 도구
    (rules_rust의 `process_wrapper`)의 링크에서 멈췄다. 여기서 링크하는 것은 exec 도구
    (process_wrapper·build script·proc macro)뿐이고, 발행하는 아카이브는 정적 라이브러리라
    링크하지 않으므로 내용이 링커에 달려 있지 않다. 160이 받는 lld 24는 작은 C 프로그램을 같은
    SDK에 링크했으므로 이 줄은 뺄 수 있을지 모른다. 아직 빼고 세워 보지는 않았다.
  - **C++ 하한을 macOS 11로** 둔다 (위).

플랫폼은 Skia의 `BUILD.gn`이 mac에서는 원래 Bazel에 넘기고(`mac_arm64_hermetic`),
산출물 이름도 Linux와 같은 `lib*.a`라 Android·Windows의 나머지 패치는 들지 않는다.

**rust 쪽 C++ 브리지는 다른 clang으로 컴파일된다.** GN은 Xcode의 Apple clang 21,
Bazel은 스스로 받은 clang 24다 (157까지는 22). 헤더와 libc++는 같은 SDK의 것이라 ABI는 같다.
`toolchain.json`의 `rust_bridge_compiler_version`이 뒤엣것을 적는다.

**crate 판번이 Windows와 다르다.** mac은 `MODULE.bazel`을 고치지 않아 Skia가 고정한
lock 그대로 선다 (160에서 `cc` 1.11.2 등). 고지 사본은 `third_party/rust-licenses/mac-arm64`이고,
Rust 표준 라이브러리의 고지는 `rust_host_tools`가 아니라 대상 도구사슬 저장소
(`rust_macos_aarch64__aarch64-apple-darwin__stable_tools`)에 있다 — arm64 Mac은 호스트와
대상이 같아 rules_rust가 `rust_host_tools`를 따로 두지 않는다. `refresh_rust_licenses.ps1`과
`pack_skia.ps1`이 두 자리를 다 본다.

### 9.5 rust 아카이브를 걷는 법

8.5·8.7과 같은 일을 한다 — 디버그 정보를 걷고, Skia·libc++ 오브젝트 중 다른 아카이브에도
있는 것을 뺀다 (Release 586개, 남는 강한 "중복"은 clang이 weak로 내는 `___clang_call_terminate`
하나다). 다만 Xcode에는 `llvm-objcopy`·`llvm-ar`가 없고, 있는 도구 중 둘은 쓸 수 없었다.

- **Xcode의 `strip -S`는 기호 이름을 바꾼다.** 디버그 정보와 함께 rust 기호의
  `.llvm.<해시>` 꼬리를 떼어, 서로 다른 codegen unit의 내부 기호 둘
  (`drop_in_place<ffi_rs::Reader>` 등)이 같은 이름이 되었다. 그 아카이브로 링크하면 ld가
  `duplicate symbol`을 낸다. 걷기 전 아카이브로는 깨끗하다.
- **`ld -r -S`**는 오브젝트의 기호 표를 다시 쓴다 (지역 기호가 늘었다). 버렸다.

그래서 `llvm-objcopy --strip-debug`를 쓰고, 그것은 **Bazel이 rust 빌드에 받아 둔 clang
꾸러미**(`external/*clang_mac*/bin/llvm-objcopy`)에서 찾는다. rust 갈래를 세운 기계라면
있다. 캐시를 지웠다면 `-ObjcopyPath`로 다른 LLVM의 것을 준다. 멤버 빼기와 심볼 표는
Xcode의 `ar d`·`ranlib`가 한다.

같은 자리에서 **내장 bitcode**(`__LLVM,__bitcode`·`__cmdline`)도 걷는다. Rust 표준 라이브러리의
오브젝트가 rustc의 LTO를 위해 담고 나오는 것으로 Release rust 아카이브의 3분의 2였다
(걷은 뒤 3.2 MB). Xcode 14부터 ld는 그것을 읽지 않는다. 더 중요한 이유가 있다 — 그것이
있으면 Xcode의 `llvm-nm`이 Mach-O 기호표 대신 **bitcode의 기호**를 읽어, 중복을 고르는
쪽이 `_Unwind_Resume` 같은 미정의 기호를 못 본다. 그래서 mac에서는 먼저 걷고, 걷은
아카이브로 고른다.

하나 더 — Mach-O에서 `llvm-nm --undefined-only`는 형 글자 없이 이름만 적는다
(`member.o: _name`, ELF는 `U name`). 처음의 파서는 그 줄을 버려 미정의 기호를 하나도 못
읽었고, rust 코드가 찾는 cxx 브리지 멤버(`rs_srcs.o`)까지 뺐다. 링크가 `SkStreamAdapter`
기호 넷에서 깨져 드러났다. 지금은 이름 하나뿐인 줄을 미정의로 읽는다.

### 9.6 소비자가 지킬 것과 확인

1. **framework 다섯을 링크한다**: `CoreFoundation`, `CoreGraphics`, `CoreText`,
   `Metal`, `Foundation`. `features.json`의 core `system_libraries`에 `.framework`로 적혀
   있다. 하나씩 빼 보면 CoreGraphics·CoreText·Metal·Foundation은 링크가 깨진다.
   CoreFoundation은 Foundation이 다시 내보내 빠져도 서지만, Skia가 CF 함수를 직접
   부르므로 목록에 둔다. 기능별 아카이브는 새 framework를 요구하지 않는다 — 텍스트의
   ICU는 `dlopen`으로 연다.
2. **링크 순서는 Android와 같게** 권한다 (core → 기능 → rust 둘). Apple의 ld는 순서로
   정의를 고르지 않지만 같은 명령줄을 쓰게 하려는 것이다. `-Wl,--allow-multiple-definition`
   같은 것은 들지 않는다 — Skia의 `BUILD.gn`도 mac에서는 그 플래그를 주지 않는다.
3. **하한은 macOS 11이다.** 그보다 낮게 겨누면 ld가 `built for newer macOS version`을
   낸다. `probe_features.ps1`은 `-mmacosx-version-min=11.0`으로 링크하고 **ld의 경고가 하나라도
   있으면 실패로 본다.**
4. **Metal 장치는 소비자가 만든다.** `MTLCreateSystemDefaultDevice()`와 `newCommandQueue`를
   `GrMtlBackendContext`에 넘긴다. 둘 다 +1로 받으므로 `sk_cfp`가 그대로 가진다.
   `tools/feature_probe.cpp`의 `ProbeMetal`은 Objective-C 없이 C++로 그렇게 한다.
5. 정의는 다른 대상과 같고 GPU만 바뀐다: `SK_GANESH`, `SK_METAL`.

`probe_features.ps1 -Target mac-arm64`는 Windows처럼 **그 자리에서 실행한다.** 열한 갈래
(base·인코더 둘·svg·text·avif·skottie·겹친 둘·`text_fallback`·`metal`)가 Release·Debug
모두 통과했다. `metal`은 Apple M5 Ultra에서 Ganesh로 그리고 되읽었고, `text`는
`libicucore`를 열어 아랍어·힌디어·ZWJ 이모지를 지났다. 기기마다 다른 것 둘은 기록만
한다 — 옛한글 조합은 기본 한글 글꼴(Apple SD Gothic Neo)에 없어 세 클러스터로 남고,
ZWJ 가족 이모지는 Apple Color Emoji가 합자를 가져 하나로 나온다.

Release 실행 파일 크기 (`-dead_strip`, 바이트, `55ad93ee3c`):

| 갈래 | 크기 | base 대비 | 링크된 표지 |
| --- | --- | --- | --- |
| base | 3,615,840 | | |
| png_encode | 3,766,056 | +150,216 | png encode |
| jpeg_encode | 3,914,088 | +298,248 | jpeg encode |
| svg | 4,278,224 | +662,384 | expat, svg |
| text | 5,026,432 | +1,410,592 | harfbuzz |
| avif | 5,534,768 | +1,918,928 | avif |
| skottie | 4,447,544 | +831,704 | skottie |
| text_fallback | 5,322,888 | +1,707,048 | harfbuzz |
| metal | 5,719,136 | +2,103,296 | |

base에 어떤 표지도 링크되지 않는다 — 기능을 쓰지 않는 소비자에게 기능 아카이브가
들어오지 않는다는 6장의 원칙이 mac에서도 선다.

### 9.7 생산자의 경로

8.7과 같은 그물이다. `build_skia.ps1`이 `-ffile-prefix-map`을 `extra_cflags`와
`extra_asmflags`에 붙인다 — mac에는 Objective-C++(`.mm`, Metal과 CoreText)이 많아
`extra_cflags_c`·`_cc`로는 닿지 않는다. 바꾸는 것은 저장소(→ `skia-prep`)와 Xcode의
자리(→ `xcode`)다. 뒤엣것은 SDK 헤더가 DWARF에 남기 때문이고, `~/Applications`에 둔
Xcode라면 사용자 이름이 실린다. 공개 `args.gn`에서는 `pack_skia.ps1`이 그 자리를
`<xcode 27.2 (27B52)>`로 가린다. Bazel의 출력 자리(`/private/var/tmp/_bazel_<사용자>`)는
rust 아카이브의 디버그 정보와 함께 걷힌다. 두 구성 모두 `pack_skia.ps1`의 검사를 지나고,
따로 훑어도 사용자 이름이 나오지 않았다.

## 10. iOS 대상 (2026-11-25)

iPhone·iPad용 패키지다. 대상이 둘이다.

| 대상 | 무엇인가 | LC_BUILD_VERSION |
| --- | --- | --- |
| `ios-arm64` | iPhone·iPad 기기. 앱을 내는 것은 이쪽이다 | 2 (iOS) |
| `ios-arm64-simulator` | Apple Silicon Mac의 iOS 시뮬레이터 | 7 (iOS simulator) |

같은 arm64라도 기기와 시뮬레이터는 서로 링크되지 않는 다른 플랫폼이라 패키지가 따로다.
배치는 다른 대상과 같다 — xcframework가 아니라 Skia 트리 모양의 zip 하나씩이다. 두
패키지를 xcframework로 묶을지는 소비자의 몫이다. x86_64 시뮬레이터와 arm64e는 내지 않는다.
발행 갈래는 다른 대상과 같은 rust png다. 이 장의 실측은 macOS 27.2(arm64), Xcode 27.2,
iOS SDK 27.2에서 했다. Skia는 157 분기점(`b94213a11b`)에서 처음 세웠고 m157 머리(`174579d74e`)와
m160(`55ad93ee3c`)으로 옮기며 다시 세웠다 (7.3, 7.4). 아래 크기는 160의 것이다.

### 10.1 준비

9.2와 같다 — 같은 Mac, 같은 submodule, 같은 Skia 트리다. 더 드는 것은 Xcode의 **iOS 플랫폼**
하나다 (Xcode > Settings > Components). 기능 probe를 돌리려면 iOS 시뮬레이터 런타임도 든다.

**mac과 iOS를 한 트리에서 번갈아 세울 수 있다.** iOS 패치는 `MODULE.bazel.lock`을 바꿔 crate
판번을 옮기므로(10.3) mac 빌드에 남으면 안 된다. 그래서 `build_skia.ps1`이 이 빌드가 걸지
않는 패치가 걸려 있으면 **먼저 뺀다** (`patch : taken out (...)`). 서로 위에 얹힌 패치가
있어 더 뺄 것이 없을 때까지 되풀이한다. 실측: iOS 네 구성을 세운 트리에서 mac을 세우자
iOS 패치 둘이 빠지고 lock이 원래로 돌아갔으며, `libskia.a`·`libharfbuzz.a`가 mac r1
패키지와 바이트까지 같았다.

### 10.2 빌드·검증·패키징

```bash
pwsh scripts/build_skia.ps1 -Target ios-arm64 -Configuration Release -RustPng
pwsh scripts/build_skia.ps1 -Target ios-arm64 -Configuration Debug   -RustPng
pwsh scripts/verify_skia_root.ps1 -Target ios-arm64
pwsh scripts/pack_skia.ps1 -Target ios-arm64 -Configuration Release -Destination build/skia-package-ios-arm64 -Archive
pwsh scripts/pack_skia.ps1 -Target ios-arm64 -Configuration Debug -Destination build/skia-package-ios-arm64-debug -Archive
```

시뮬레이터는 `-Target ios-arm64-simulator`로 같은 다섯 줄이다.

| 자산 | 압축 | 푼 뒤 |
| --- | --- | --- |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-release.zip` | 11.4 MB | 32.4 MB |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-debug.zip` | 181.5 MB | 717.6 MB |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-simulator-release.zip` | 11.5 MB | 32.6 MB |
| `skia-prep-55ad93ee3cf7-r1-ios-arm64-simulator-debug.zip` | 181.6 MB | 718.2 MB |

크기와 아카이브 목록은 mac과 같다. 라이브러리 이름도 같다 — `features.json`의 `ios-arm64`·
`ios-arm64-simulator` 목록은 `mac-arm64`의 것을 그대로 옮겼다. Bazel 캐시는 mac·iOS 둘을
세운 뒤 5 GB다.

`verify_skia_root.ps1`이 iOS에서 더 보는 것:

- args의 `ios_use_simulator`가 대상과 맞는가, `ios_min_target`이 있는가.
- 아카이브 member의 **플랫폼**(LC_BUILD_VERSION 2·7)이 대상과 맞는가. 기기와 시뮬레이터는
  CPU가 같아 CPU 검사로는 가려지지 않는다.
- **fat 아카이브가 아닌가** (arm64e가 붙으면 fat이 된다, 아래).
- 모든 대상에 더한 검사 하나 — **ICU 아카이브에 runtime 로더가 들었는가.** 처음 세운 iOS의
  `libskunicode_icu.a`는 mac의 70 KB가 아니라 14 MB였다. BUILD.gn이 runtime 로더를 iOS에서
  켜지 않아 ICU 전체를 컴파일해 넣은 것인데, args의 `skia_use_runtime_icu = true`는 그대로라
  다른 검사를 다 지났다. 이제 아카이브에 로더의 문자열(`SKIA_PREP_ICU_DISABLE`)이 있는지 본다.

### 10.3 다른 대상과 다른 것

**args**는 `skia-ui-ios-arm64-{release,debug}.gn`과 `skia-ui-ios-arm64-simulator-{release,debug}.gn`이다.
mac의 것과 GPU(Metal)·글꼴(CoreText)·ICU(libicucore)·코덱·기능이 같고, 다른 것은 셋이다.

- `target_os = "ios"`, `ios_use_simulator`(기기 false, 시뮬레이터 true).
- **`ios_min_target = "15.0"`** — 배포 하한(IPHONEOS_DEPLOYMENT_TARGET)이다. Xcode 27이 받는
  가장 낮은 값(SDK의 `SupportedTargets.iphoneos.MinimumDeploymentTarget`)이다. mac과 달리
  GN이 스스로 정하지 않아, 주지 않으면 SDK 판번(27)이 하한이 된다.
- `toolchain.json`은 `macos_sdk`·`macos_deployment_target` 자리에 **`ios_sdk`·
  `ios_deployment_target`·`ios_simulator`**를 적는다. 나머지 키는 mac과 같다.

**패치**는 셋이 더해진다 (mac의 rust 패치 위에).

- `ios-arm64-only`(png 갈래와 무관) — Skia의 GN은 iOS arm64에 `-arch arm64 -arch arm64e`를
  준다. 모든 오브젝트와 아카이브가 두 slice를 묶은 fat 파일이 되어 `libskia.a`가 27 MB였다
  (mac은 13 MB). 서드파티 앱은 App Store에 arm64e를 낼 수 없고 rust 아카이브는 arm64뿐이라
  arm64만 남긴다.
- `runtime-icu-system`(공통, 고쳤다) — iOS에서도 runtime 로더를 세우고 libicucore를 연다.
  iOS는 `SK_BUILD_FOR_MAC`이 아니라 `SK_BUILD_FOR_IOS`를 정의해 로더가 둘을 다 본다.
  `libicucore.A.dylib`는 iOS에도 있고(dyld shared cache) SDK가 `libicucore.tbd`로 내보인다.
  mac 쪽 오브젝트는 바이트까지 그대로다.
- `bazel-rust-ios`(rust) — rust png의 iOS 빌드. Skia 157의 iOS Bazel 도구사슬은 쓸 수 없었다.
  `.bazelrc`가 등록하는 `clang_ios_arm64_toolchain`의 `@clang_ios` 저장소를 `MODULE.bazel`이
  정의하지 않고("No repository visible as '@clang_ios'"), 받을 clang 15.0.1은 지금의 libc++
  헤더에 너무 낡았으며, 플래그는 언제나 시뮬레이터를 겨눈다. 그래서 **mac 도구사슬(160에서 clang 24)에
  iOS SDK를 물린다.**
  - `download_mac_toolchain.bzl`이 iPhoneOS·iPhoneSimulator SDK도 symlink하고, SDK마다
    컴파일 파일 묶음과 layering check용 module map을 낸다 (module map이 없으면
    `module //src/core:core does not depend on a module exporting 'cstdint'`로 멈췄다).
  - `mac_toolchain_config.bzl`에 `sdk`·`target_triple` 속성 둘. mac의 동작은 그대로다.
  - `toolchain/BUILD.bazel`에 기기(`arm64-apple-ios15.0`)·시뮬레이터
    (`arm64-apple-ios15.0-simulator`) 도구사슬, `.bazelrc`가 낡은 것 대신 둘을 등록한다.
  - `bazel/platform`에 `ios_arm64_hermetic`·`ios_simulator_arm64_hermetic`. rules_rust는
    `aarch64-apple-ios`와 `-sim`을 apple_support의 device/simulator 제약으로 가르므로
    플랫폼마다 하나씩 단다 (`MODULE.bazel`에 apple_support를 직접 의존으로 더한다 — rules_rust가
    이미 끌어오는 판번이라 모듈 그래프는 그대로다).
  - `MODULE.bazel`의 Rust 대상에 `aarch64-apple-ios-sim`을, crate 지원 목록에 iOS 둘을 더한다.
  - `BUILD.gn`이 iOS arm64에서 Bazel에 그 플랫폼을 넘긴다 (mac에서 이미 하듯이).

  **lock째 담는다** (8.4의 Android와 같은 이유). crate 확장의 입력이 바뀌면 Bazel이 고정되지
  않은 전이 crate를 그날의 crates.io로 다시 푼다 — 2026-11-25에 `cc` 1.4.4 → 1.11.3,
  `crc32fast` 1.5.1 → 1.5.6 등 26개가 옮겨 갔다. 160에서도 2026-12-22에 다시 풀었다 (`cc` 1.11.2 →
  1.15.0 등 17개). 그래서 **crate 판번이 mac과 다르고**, 고지
  사본도 따로다 (`third_party/rust-licenses/ios-arm64`). 기기와 시뮬레이터는 같은 lock으로
  같은 crate가 서서 사본 하나를 함께 쓴다.

Bazel 쪽 iOS 도구사슬이 하는 일은 컴파일과 아카이브뿐이다. rust 정적 라이브러리는 링크하지
않고, 빌드 도구(build script·proc macro)는 mac 도구사슬로 선다.

### 10.4 소비자가 지킬 것과 확인

1. **framework는 mac과 같은 다섯이다**: `CoreFoundation`, `CoreGraphics`, `CoreText`,
   `Metal`, `Foundation`. UIKit은 들지 않는다 — CoreText 쪽이 UIKit 기호를 `dlsym`으로 찾는다.
2. **하한은 iOS 15.0이다.** `-miphoneos-version-min=15.0`(시뮬레이터는
   `-target arm64-apple-ios15.0-simulator`)보다 낮게 겨누면 ld가 경고한다.
3. **기기용과 시뮬레이터용을 섞지 않는다.** 섞으면 ld가 `building for 'iOS-simulator', but linking
   in object file ... built for 'iOS'`로 멈춘다 (실측). 둘 다 쓰는 앱은 둘을 xcframework로 묶거나 SDK마다
   다른 자리를 링크한다.
4. 정의·Metal 장치·링크 순서는 mac과 같다 (9.6).

`probe_features.ps1 -Target ios-arm64-simulator`는 세운 실행 파일을 **부팅된 시뮬레이터에서
`xcrun simctl spawn`으로 돌린다** (`-Simulator`로 이름이나 UDID를 고른다. 부팅은 사람이 한다:
`xcrun simctl boot "iPhone 18 Pro"`). 열한 갈래가 iPhone 18 Pro와 iPad mini(A20 Pro)
시뮬레이터에서 Release, iPhone에서 Debug로 모두 통과했다. `metal`은 시뮬레이터의 GPU로
Ganesh를 돌렸고, `text`는 시뮬레이터의 `libicucore`를 열었다. 160은 iPhone 18 Pro(iOS 27.2)에서
Release·Debug 모두 통과했다.

`-Target ios-arm64`(기기)는 **링크까지만** 본다 (Android와 같다) — 기기에서 명령줄 실행 파일을
돌리려면 서명된 앱 꾸러미가 든다. 열한 갈래가 Release·Debug 모두 경고 없이 링크됐다.

**160은 실기기에서도 돌렸다** (2026-12-22, iPad Pro 11형 `iPad8,1`, A12X, iPadOS 26.7.3). 링크된
실행 파일을 그대로 서명된 앱 꾸러미에 넣어 `xcrun devicectl device process launch --console`로
띄웠다 — `main`만 있는 실행 파일도 곧 끝나면 앱으로 돈다. 열한 갈래가 Release·Debug 모두 통과했다.
`metal`은 A12X의 GPU에서 Ganesh로 그리고 되읽었고, `text`는 기기의 `libicucore`를 열었다. 옛한글은
mac과 같이 글꼴이 없어 세 클러스터로 남는다. 할 때 걸린 것 셋:

- Info.plist에 `CFBundleName`이나 `CFBundleDisplayName`이 없으면 설치가 거부된다.
- 무료 개발자 계정은 기기 하나에 개발용 앱을 셋까지만 둔다. 넘으면 설치가 거부된다.
- 처음에는 기기의 설정 > 일반 > VPN 및 기기 관리에서 개발자를 신뢰해야 실행된다. 갈래마다 지우지
  않고 덮어 설치하면 한 번으로 끝난다.

Release 실행 파일 크기 (바이트, `-dead_strip`, `55ad93ee3c`):

| 갈래 | 기기 | 시뮬레이터 |
| --- | --- | --- |
| base | 3,586,112 | 3,613,616 |
| svg | 4,259,344 | 4,275,584 |
| text | 4,967,112 | 5,024,064 |
| avif | 5,391,360 | 5,515,280 |
| skottie | 4,443,520 | 4,461,224 |
| metal | 5,687,928 | 5,715,328 |

base에 기능 표지가 하나도 링크되지 않는 것은 다른 대상과 같다.
