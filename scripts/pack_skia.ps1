# 손으로 빌드한 Skia에서 **배포할 것만** 골라 패키지를 만든다.
#
# 소비자는 Skia 소스 트리도, external submodule도, gn·ninja·bazelisk도 필요 없다.
# 필요한 것은 헤더와 정적 라이브러리와 고지뿐이고, 이 스크립트가 그것만 뽑는다.
# 실측: Skia 트리 1,891 MB → 패키지 111 MB (Release). 그 패키지만으로 당시 소비자였던 skia-ui와
# 예제 실행 파일이 전부 빌드된다.
#
# 나오는 것의 배치는 **Skia 트리와 같다.** 그래서 소비자의
# cmake/dependencies/skia.cmake가 이 패키지를 Skia 트리와 구별하지 않는다 —
# LUIL_SKIA_ROOT를 여기로 돌리는 것으로 끝난다.
#
#   package/
#     include/              Skia 공개 헤더 (include/third_party/ 는 뺀다)
#     modules/skcms/        공개 헤더가 include/ 밖에서 참조하는 유일한 것
#     LICENSE               Skia 원문. 헤더가 소스 형태로 나가므로 필수다
#     NOTICE.md             정적으로 들어간 모든 것의 고지를 모은 한 장
#     VERSION.json          Skia 밀번·commit·png 갈래·패치·파일별 SHA-256
#     out/skia-ui-release/  *.lib *.a args.gn
#     out/skia-ui-debug/    (Debug도 함께 만들 때)
#
# 대상은 -Target이 정한다 (build_skia.ps1과 같은 값). 읽는 자리는 대상마다
# 다르지만 **패키지 안의 배치는 같다** — out/skia-ui-{구성}. 소비자는 대상별
# 패키지를 받아 같은 경로를 읽는다. Android 패키지는 그것을 세운 호스트(Linux(WSL)나
# Apple Silicon Mac)에서 만든다 — toolchain.json이 가리키는 NDK의 llvm-*를 쓴다.
#
# NOTICE.md를 패키지가 스스로 들고 다니는 이유는 고지 의무 때문이다.
# 소비자에게는 Skia의 third_party/externals가 없으므로 거기서 라이선스 원문을
# 읽을 수 없다. 그 자리에서 읽던 소비자의 generate_notices.cmake도 이 파일
# 하나를 읽는 쪽으로 옮겨 간다.

[CmdletBinding()]
param(
    [string]$SkiaRoot,
    [ValidateSet('Debug', 'Release')]
    [string[]]$Configuration = @('Release'),
    [ValidateSet('win-x64', 'android-arm64', 'mac-arm64', 'ios-arm64', 'ios-arm64-simulator')]
    [string]$Target = 'win-x64',
    # build_skia.ps1의 -OutputSuffix와 같은 값이다. 읽는 자리만 바뀐다 —
    # **패키지 안의 배치는 언제나 out/skia-ui-{구성}이다.** 소비자의 계약이 그것이다.
    [string]$OutputSuffix,
    [string]$Destination,
    [switch]$Archive,
    # 같은 Skia commit에서 나온 패키지를 구별하는 번호다. 자세한 것은 아래
    # $package_revision의 주석에 있다.
    [int]$PackageRevision,
    [string]$BazeliskPath,
    # mac·iOS에서 rust 아카이브의 디버그 정보를 걷는 llvm-objcopy다. Xcode에는 없다.
    # 주지 않으면 Bazel이 rust 빌드에 받아 둔 clang 꾸러미의 것을 찾는다 (Resolve-MacObjcopy).
    [string]$ObjcopyPath,
    [string]$RustLicenseRoot,
    # include/third_party/ 는 vulkan·dawn 헤더 20.7 MB다.
    # win-x64의 GN args는 vulkan을 끄므로 아무것도 그것을 열지 않는다
    # (헤더를 지운 트리로 clean 재빌드해 확인했다). android-arm64는 vulkan을
    # 켜지만 역시 필요 없다 — include/private/gpu/vk/SkiaVulkan.h가 그 헤더를
    # 여는 것은 SK_USE_INTERNAL_VULKAN_HEADERS일 때뿐이고, 그것은 Skia 자신의
    # 컴파일에만 붙는 정의다. 소비자는 NDK의 <vulkan/vulkan_core.h>로 선다
    # (tools/android_probe.cpp가 그렇게 컴파일되어 기기에서 돈다).
    # 다른 backend로 빌드한 Skia를 담을 때만 이 스위치를 준다.
    [switch]$IncludeVendorHeaders,
    # zip 이름의 구성 뒤에 붙는다. Release 심볼 자산을 낼 때 '-symbols'를 준다
    # (build_skia.ps1 -DebugInfo -OutputSuffix '-sym'로 세운 것을 -OutputSuffix '-sym'로
    # 읽어 싼다). 기본 자산과 이름이 갈려야 받는 쪽이 고를 수 있다.
    [string]$ArchiveSuffix
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$repository_root = Split-Path -Parent $PSScriptRoot
$is_android = $Target -like 'android-*'
$is_mac = $Target -like 'mac-*'
$is_ios = $Target -like 'ios-*'
$is_ios_simulator = $Target -like 'ios-*-simulator'
# mac과 iOS는 같은 Xcode 도구로 싸고 배치도 같다. 갈리는 것은 패치 목록과 toolchain 키뿐이다.
$is_apple = $is_mac -or $is_ios
$target_part = if ($is_android -or $is_apple) { "$Target-" } else { '' }
# rust crate 고지 사본의 자리다. iOS 기기와 시뮬레이터는 같은 lock(skia-160-bazel-rust-ios.patch)으로
# 같은 crate가 서므로 사본 하나(ios-arm64)를 함께 쓴다.
$license_target = if ($is_ios) { 'ios-arm64' } else { $Target }
if (-not $SkiaRoot) {
    $SkiaRoot = Join-Path $repository_root 'third_party\skia'
}
if (-not (Test-Path -LiteralPath $SkiaRoot -PathType Container)) {
    throw "The Skia tree was not found: $SkiaRoot"
}
$skia_root = (Resolve-Path -LiteralPath $SkiaRoot).Path
if (-not (Test-Path -LiteralPath (Join-Path $skia_root 'include\core\SkCanvas.h'))) {
    throw @"
The Skia tree is incomplete: $skia_root
Run: git submodule update --init third_party/skia
"@
}
if (-not $Destination) {
    $Destination = Join-Path $repository_root 'build\skia-package'
}

# win-x64는 luil CMakeLists.txt의 LUIL_SKIA_COMPONENTS에서 png 갈래 몫을 뺀 목록이다
# (파일 이름 그대로). verify_skia_root.ps1도 같은 목록을 갖는다.
# android-arm64에서는 libpng과 zlib이 png 갈래와 무관하게 들어간다 — freetype이
# 컬러 이모지 때문에 끌어온다. mac-arm64·iOS 둘은 Windows와 같은 모양이다 (verify_skia_root.ps1).
if ($is_apple) {
    $components = @(
        'libskia.a', 'libskcms.a',
        'libjpeg.a', 'libjpeg12.a', 'libjpeg16.a',
        'libwebp.a', 'libwebp_sse41.a', 'libwuffs.a')
    $libpng_components = @('libpng.a', 'libzlib.a')
}
elseif ($is_android) {
    $components = @(
        'libskia.a', 'libskcms.a',
        'libjpeg.a', 'libjpeg12.a', 'libjpeg16.a',
        'libwebp.a', 'libwebp_sse41.a', 'libwuffs.a',
        'libfreetype2.a', 'libexpat.a', 'libpng.a', 'libzlib.a', 'libcpu-features.a')
    $libpng_components = @()
}
else {
    $components = @(
        'skia.lib', 'skcms.lib', 'spirv_cross.lib', 'd3d12allocator.lib',
        'libjpeg.lib', 'libjpeg12.lib', 'libjpeg16.lib',
        'libwebp.lib', 'libwebp_sse41.lib', 'wuffs.lib')
    $libpng_components = @('libpng.lib', 'zlib.lib')
}
$rust_png_components = @('librust_png_ffi_rs.a', 'libcxx_cc.a')

# 기능별 아카이브다 (SVG·텍스트·Skottie·AVIF). 목록은 third_party/features.json이 들고
# 있고, scripts/probe_features.ps1이 같은 목록으로 기능마다 링크해 본다. 위의 core 목록은
# 그 파일의 core와 같다 — 소비자가 지금 링크하는 것이 그것이라 여기 그대로 둔다.
$feature_map = Get-Content -Raw -LiteralPath (Join-Path $repository_root 'third_party\features.json') |
    ConvertFrom-Json
$feature_components = @($feature_map.features.PSObject.Properties |
        Where-Object { $_.Name -ne 'core' } |
        ForEach-Object { $_.Value.libraries.$Target } |
        Select-Object -Unique)
$core_listed = @($feature_map.features.core.libraries.$Target | Where-Object { $_ -notin $rust_png_components })
if (Compare-Object $core_listed $components) {
    throw 'third_party/features.json lists a different core than pack_skia.ps1. Keep the two in step.'
}
$components += $feature_components

# 모듈의 공개 헤더다. 패키지 루트에서 같은 상대 경로로 놓인다 (luil은 패키지 루트를
# include 경로로 잡는다). 이 헤더들이 여는 Skia 내부 헤더(src/core/SkTHash.h 등)는
# 아래 3단계가 include를 따라가 함께 싣는다.
$module_header_directories = @(
    'modules/svg/include', 'modules/skshaper/include', 'modules/skunicode/include',
    'modules/skparagraph/include', 'modules/skottie/include', 'modules/sksg/include',
    'modules/skresources/include')
# FactoryHelpers.h는 skshaper의 공개 헤더 목록(skia_shaper_public)에 든다. 소비자의
# 정의로 SkShapers::BestAvailable()을 고르는 inline 헬퍼다.
$module_header_files = @('modules/skshaper/utils/FactoryHelpers.h')

# 같은 Skia commit에서 나온 패키지를 구별하는 번호다.
#
# 태그와 자산 이름이 Skia의 commit만 담았던 동안에는, 소스가 같고 **빌드가 다른**
# 두 패키지를 가리킬 이름이 없었다. 도구사슬을 바꾼 지금 그 일이 실제로 일어난다 —
# 같은 0873ec16을 MSVC로 세운 것과 clang-cl로 세운 것은 성능이 다른 물건이다.
#
#   r1  MSVC. 태그·자산 이름에 번호가 없다 (이 번호를 붙이기 전에 발행했다).
#   r2  clang-cl. CPU 래스터 파이프라인이 SIMD 경로로 선다.
#
# 다시 세울 이유(도구사슬 판번, GN args, 패치)가 생기면 하나 올린다. Skia commit이
# 바뀌면 이름의 commit 부분이 바뀌므로 1로 되돌린다.
#
# **대상마다 따로 센다.** 같은 물건의 재빌드를 가르는 번호이고, 두 대상은 서로
# 무관한 이유로 다시 선다. android-arm64의 r1은 첫 Android 패키지다.
#
#   win-x64 r3  prefix map을 더해 Debug 디버그 정보에서 생산자 경로를 걷었다.
#               r2 Debug 자산에는 사용자 이름이 실려 있다 (docs/skia-build.md 8.7).
#               그리고 기능별 아카이브(SVG·텍스트·Skottie·AVIF)가 더해졌다.
#               r3은 이 둘을 함께 실은 첫 발행이다.
#   android-arm64 r2  기능별 아카이브(SVG·텍스트·Skottie·AVIF)가 더해졌다.
#
# 여기까지가 Skia 152(0873ec164a)의 판번이다. 157(b94213a11b, chrome/m157)로 옮기며
# 두 대상 모두 1로 되돌렸다. mac-arm64의 r1은 첫 macOS 패키지다 (Skia 157).
# 같은 157 안에서 m157 머리(174579d74e, 2026-11-18)로 옮기며 다시 모두 1이다 —
# 이름의 commit 부분이 b94213a11b3a에서 174579d74ec7로 바뀐다.
# 160(55ad93ee3c, chrome/m160)으로 옮기며 다시 모두 1이다.
$package_revisions = @{
    'win-x64'       = 1
    'android-arm64' = 1
    'mac-arm64'     = 1
    # 첫 iOS 패키지다 (Skia 157). 기기와 시뮬레이터는 따로 센다.
    'ios-arm64'           = 1
    'ios-arm64-simulator' = 1
}
$package_revision = $package_revisions[$Target]

$externals_root = Join-Path $skia_root 'third_party\externals'

# 정적으로 들어가는 것의 고지다. 순서가 NOTICE.md의 순서다.
#
# 여기 담긴 것 중 셋은 당시 소비자였던 skia-ui의 generate_notices.cmake에 **없던 것**이다.
#  - libjpeg-turbo의 README.ijg : LICENSE.md는 IJG 라이선스를 참조만 하고
#    원문은 이 파일에 있다. IJG 라이선스는 문서에 원문 동봉을 요구한다.
#  - d3d12allocator의 NOTICES.txt : LICENSE.txt만 읽고 있었다.
#  - rust crate 전부 : bazel 캐시에만 있어 트리에서 읽을 자리가 없었다.
#    아래 Get-RustCrateNotice가 캐시에서 걷는다.
#
# 대상마다 들어가는 것이 다르다. win-x64는 Direct3D backend의 셋(SPIRV 둘,
# D3D12MA)을, android-arm64는 Vulkan 할당기와 글꼴 길(freetype·expat)과
# freetype이 끌어오는 libpng·zlib과 NDK의 cpu-features를 싣는다. mac-arm64는 더하는
# 것이 없다 — Metal·CoreText·ICU가 모두 시스템의 것이다.
#
# freetype은 FTL과 GPLv2 중 하나를 고르는 이중 라이선스다. 이 패키지는 **FTL을
# 고른다** — LICENSE.TXT(고르는 규칙)와 docs/FTL.TXT(본문)를 함께 싣는다. FTL은
# 제품 문서에 FreeType을 밝히라고 요구하므로 그 의무가 앱을 내는 쪽으로 넘어간다.
# NOTICE.md 머리에 그 문장을 적는다.
#
# 항목마다 id가 있다. NOTICE.json이 "어느 아카이브·기능이 어느 고지를 요구하는가"를
# 그 id로 적는다 (아래 5단계). 한 구성요소가 원문 파일을 여럿 두면 id를 같이 쓴다.
#
# 기능 아카이브의 고지는 언제나 싣는다 — 패키지에 그 아카이브가 들어 있기 때문이다.
# 앱이 어느 것을 실어야 하는가는 NOTICE.json의 features가 말한다.
#   HarfBuzz(Old MIT), ICU(Unicode License V3; 헤더로만 쓰고 데이터는 싣지 않는다),
#   libavif(BSD-2), libgav1(Apache-2.0), libyuv(BSD-3 + 특허 허여), Windows의 expat(MIT).
$common_notices = @(
    @{ id = 'skia'; name = 'Skia'; path = (Join-Path $skia_root 'LICENSE') },
    @{ id = 'skcms'; name = 'skcms'; path = (Join-Path $skia_root 'modules\skcms\README.chromium') })
if ($is_android) {
    $common_notices += @(
        @{ id = 'vulkanmemoryallocator'; name = 'Vulkan Memory Allocator'; path = (Join-Path $externals_root 'vulkanmemoryallocator\LICENSE.txt') },
        @{ id = 'freetype'; name = 'FreeType - license choice'; path = (Join-Path $externals_root 'freetype\LICENSE.TXT') },
        @{ id = 'freetype'; name = 'FreeType - The FreeType Project License (FTL)'; path = (Join-Path $externals_root 'freetype\docs\FTL.TXT') })
}
elseif (-not $is_apple) {
    $common_notices += @(
        @{ id = 'spirv-cross'; name = 'SPIRV-Cross'; path = (Join-Path $externals_root 'spirv-cross\LICENSE') },
        @{ id = 'spirv-headers'; name = 'SPIRV-Headers'; path = (Join-Path $externals_root 'spirv-headers\LICENSE') },
        @{ id = 'd3d12allocator'; name = 'D3D12 Memory Allocator'; path = (Join-Path $externals_root 'd3d12allocator\LICENSE.txt') },
        @{ id = 'd3d12allocator'; name = 'D3D12 Memory Allocator - Notices'; path = (Join-Path $externals_root 'd3d12allocator\NOTICES.txt') })
}
$common_notices += @(
    @{ id = 'expat'; name = 'Expat'; path = (Join-Path $externals_root 'expat\COPYING') },
    @{ id = 'libjpeg-turbo'; name = 'libjpeg-turbo'; path = (Join-Path $externals_root 'libjpeg-turbo\LICENSE.md') },
    @{ id = 'libjpeg-turbo'; name = 'libjpeg-turbo - IJG License'; path = (Join-Path $externals_root 'libjpeg-turbo\README.ijg') },
    @{ id = 'libwebp'; name = 'libwebp'; path = (Join-Path $externals_root 'libwebp\COPYING') },
    @{ id = 'wuffs'; name = 'Wuffs'; path = (Join-Path $externals_root 'wuffs\LICENSE') },
    @{ id = 'harfbuzz'; name = 'HarfBuzz'; path = (Join-Path $externals_root 'harfbuzz\COPYING') },
    @{ id = 'icu'; name = 'ICU (headers, and the bidi subset compiled into skunicode_libgrapheme; no ICU data ships)'; path = (Join-Path $externals_root 'icu\LICENSE') },
    @{ id = 'libgrapheme'; name = 'libgrapheme'; path = (Join-Path $externals_root 'libgrapheme\LICENSE') },
    @{ id = 'libavif'; name = 'libavif'; path = (Join-Path $externals_root 'libavif\LICENSE') },
    @{ id = 'libgav1'; name = 'libgav1'; path = (Join-Path $externals_root 'libgav1\LICENSE') },
    @{ id = 'libyuv'; name = 'libyuv'; path = (Join-Path $externals_root 'libyuv\LICENSE') },
    @{ id = 'libyuv'; name = 'libyuv - Patent grant'; path = (Join-Path $externals_root 'libyuv\PATENTS') })
$libpng_notices = @(
    @{ id = 'libpng'; name = 'libpng'; path = (Join-Path $externals_root 'libpng\LICENSE') },
    @{ id = 'zlib'; name = 'zlib'; path = (Join-Path $externals_root 'zlib\LICENSE') })

function Get-FileHashText {
    param([string]$path)

    return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToLowerInvariant()
}

# 패키지에 적는 시각이다. **같은 빌드 산출물이면 언제 싸도 같은 값이어야 한다** —
# 그래야 다시 싼 zip의 SHA-256이 그대로라, 해시만으로 "무엇이 바뀌었는가"를 가를 수
# 있다. 그래서 지금 시각이 아니라 담는 빌드 중 가장 늦게 끝난 것의 built_at
# (build_skia.ps1이 toolchain.json에 적는다)을 쓴다. SOURCE_DATE_EPOCH(재현 빌드의
# 관례인 유닉스 초)가 있으면 그것이 먼저다.
#
# 2026-10-20에 android-arm64 r2를 NOTICE.json 하나 때문에 다시 쌌을 때, 아카이브 29개가
# 바이트까지 같은데도 zip의 해시가 바뀌었다. 바꾼 것은 packaged_at과 zip 항목의
# 시각·순서였다.
function Get-PackageTimestamp {
    param([string[]]$toolchain_files)

    if ($env:SOURCE_DATE_EPOCH) {
        return [DateTimeOffset]::FromUnixTimeSeconds([long]$env:SOURCE_DATE_EPOCH)
    }
    $latest = $null
    foreach ($file in $toolchain_files) {
        # ConvertFrom-Json은 ISO 날짜를 DateTime으로 바꿔 줄 때도, 문자열로 둘 때도 있다
        # (pwsh 판번에 따라 다르다). 원문에서 직접 읽는다.
        $text = Get-Content -Raw -LiteralPath $file
        if ($text -notmatch '"built_at"\s*:\s*"([^"]+)"') {
            throw "toolchain.json has no built_at: $file"
        }
        $value = [DateTimeOffset]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal)
        if (-not $latest -or $value -gt $latest) {
            $latest = $value
        }
    }
    return $latest.ToUniversalTime()
}

# zip을 결정적으로 쓴다. Compress-Archive는 항목의 시각을 파일의 mtime으로, 순서를
# 디렉터리를 훑은 순서로 넣어 같은 내용에서 다른 바이트가 나온다. 여기서는 항목을
# 경로의 ordinal 순서로 정렬하고, 시각을 하나로 고정하고, 디렉터리 항목 없이 파일만
# 넣는다. 압축은 .NET의 Deflate(Optimal)이라 같은 pwsh·.NET 판번이면 같은 바이트가 난다.
# Expand-Archive와 luil의 fetch_skia.ps1은 이 zip을 그대로 푼다.
function Write-PackageZip {
    param([string]$source, [string]$destination, [DateTimeOffset]$timestamp)

    Add-Type -AssemblyName System.IO.Compression
    $root = (Resolve-Path -LiteralPath $source).Path.TrimEnd('\', '/')
    $entries = @{}
    foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
        $entries[$file.FullName.Substring($root.Length + 1).Replace('\', '/')] = $file.FullName
    }
    [string[]]$names = @($entries.Keys)
    [Array]::Sort($names, [StringComparer]::Ordinal)
    # DOS 시각은 시간대가 없다. 오프셋 0으로 넘겨 UTC 시각을 그대로 적는다 —
    # 생산자 기계의 시간대가 zip에 들어가지 않는다.
    $stamp = [DateTimeOffset]::new($timestamp.UtcDateTime.Ticks, [TimeSpan]::Zero)
    $stream = [System.IO.File]::Open($destination, [System.IO.FileMode]::CreateNew)
    $zip = [System.IO.Compression.ZipArchive]::new($stream, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($name in $names) {
            $entry = $zip.CreateEntry($name, [System.IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime = $stamp
            $input_stream = [System.IO.File]::OpenRead($entries[$name])
            $output_stream = $entry.Open()
            try {
                $input_stream.CopyTo($output_stream)
            }
            finally {
                $output_stream.Dispose()
                $input_stream.Dispose()
            }
        }
    }
    finally {
        $zip.Dispose()
        $stream.Dispose()
    }
}

# 어느 png 코덱으로 세운 빌드인지는 args.gn이 말한다.
# 발행하는 것은 rust 갈래뿐이지만 libpng 갈래는 물러설 자리로 남아 있으므로
# (skia-prep의 README) 여기서는 둘 다 만들 수 있어야 한다.
# 소비자 쪽은 rust를 요구 인자로 못 박아 이 판정을 하지 않는다.
function Get-PngCodec {
    param([string]$arguments_file)

    $text = Get-Content -Raw -LiteralPath $arguments_file
    $uses_rust = $text -match 'skia_use_rust_png_decode\s*=\s*true'
    $uses_libpng = $text -match 'skia_use_libpng_decode\s*=\s*true'
    if ($uses_rust -and $uses_libpng) {
        throw "The Skia build enables both png decoders: $arguments_file"
    }
    if (-not $uses_rust -and -not $uses_libpng) {
        throw "The Skia build has no png decoder: $arguments_file"
    }
    if ($uses_rust) { return 'rust' }
    return 'libpng'
}

# rust 갈래의 crate 고지가 놓인 자리를 찾는다.
# 원본은 bazel이 자기 output base에 받아 두는 것이고, 그 자리를 묻는 길은 bazel
# 자신뿐이라 bazelisk를 부른다. 어디에서도 찾지 못하면 rust 갈래는 고지를 채울 수
# 없으므로 **조용히 넘기지 않는다** — 고지 없이 배포하는 것이 바로 막으려는 구멍이다.
#
# 찾는 순서는 셋이다.
#   1. -RustLicenseRoot
#   2. third_party/rust-licenses/<대상>  ← 이 저장소가 떠 둔 사본
#   3. bazelisk info output_base
#
# 2가 있는 이유는 bazel 캐시가 15 GB까지 자라 평소에 지우기 때문이다. 지우고 나면
# 3은 **전체 재빌드 없이는 되살아나지 않는데**, 필요한 것은 텍스트 0.7 MB뿐이라
# 저장소가 들고 있는 편이 싸다. 배치는 bazel의 것과 같게 두어 아래 걷는 함수 둘이
# 두 자리를 구별하지 않는다.
#  - crate 목록이 바뀌면(Skia의 MODULE.bazel) 이 사본도 다시 떠야 한다. 캐시가
#    살아 있는 기계에서 3으로 한 번 돌려 대조한다.
#  - **대상마다 사본이 따로다.** Android 패치가 crate 확장의 입력을 바꿔 lock이
#    다시 풀렸고, 그쪽 crate의 패치 판번이 Windows와 다르다 (cc 1.4.4 / 1.5.1 등).
function Resolve-RustLicenseRoot {
    if ($RustLicenseRoot) {
        if (-not (Test-Path -LiteralPath $RustLicenseRoot -PathType Container)) {
            throw "The given -RustLicenseRoot was not found: $RustLicenseRoot"
        }
        return (Resolve-Path -LiteralPath $RustLicenseRoot).Path
    }

    $vendored = Join-Path $repository_root (Join-Path 'third_party\rust-licenses' $license_target)
    if (Test-Path -LiteralPath $vendored -PathType Container) {
        return (Resolve-Path -LiteralPath $vendored).Path
    }

    $bazelisk = $BazeliskPath
    if (-not $bazelisk) {
        # Windows에서만 .exe다. Linux·macOS의 실행 파일에는 확장자가 없다.
        $suffix = if ($env:OS -eq 'Windows_NT') { '.exe' } else { '' }
        $local = Join-Path $repository_root ('third_party\skia-tools\bazelisk' + $suffix)
        if (Test-Path -LiteralPath $local -PathType Leaf) {
            $bazelisk = (Resolve-Path -LiteralPath $local).Path
        }
        else {
            $command = Get-Command -Name 'bazelisk' -CommandType Application -ErrorAction SilentlyContinue |
                Where-Object { [System.IO.Path]::GetExtension($_.Source) -eq $suffix } |
                Select-Object -First 1
            if ($command) {
                $bazelisk = $command.Source
            }
        }
    }
    if (-not $bazelisk) {
        throw @"
This is a rust png build, and its crate notices were not found.

Looked in:
  third_party\rust-licenses\$license_target  (this repository's copy - it is missing)
  bazelisk info output_base          (bazelisk.exe was not found)

Do one of these:
  1. Restore third_party\rust-licenses\$license_target from git - it is the cheap path and
     needs no Bazel at all.
  2. Pass -BazeliskPath <path to bazelisk.exe>.
  3. Pass -RustLicenseRoot <the "external" directory of the Bazel output base>.
     Find it with: bazelisk info output_base   (run inside $skia_root)

Packaging the rust flavour without those notices is exactly the gap this
script exists to close, so it will not continue without them.
"@
    }

    Push-Location $skia_root
    try {
        $output_base = & $bazelisk info output_base
        if ($LASTEXITCODE -ne 0 -or -not $output_base) {
            throw "bazelisk info output_base failed with exit code $LASTEXITCODE."
        }
    }
    finally {
        Pop-Location
    }
    $external = Join-Path ("$output_base" -replace '/', '\') 'external'
    if (-not (Test-Path -LiteralPath $external -PathType Container)) {
        throw "The Bazel output base has no external directory: $external"
    }
    return (Resolve-Path -LiteralPath $external).Path
}

# crate 하나의 고지를 만든다.
# crate는 대개 MIT과 Apache-2.0을 함께 두고 소비자가 고르게 하므로 둘 다 싣는다.
function Get-RustCrateNotice {
    param([string]$external_root)

    $entries = [System.Collections.Generic.List[hashtable]]::new()
    # `crates__*` 가 //rust/png:ffi_rs 의 crate 집합이다.
    # (`cargo_bindeps__*` 는 cxxbridge-cmd 도구라 산출물에 링크되지 않는다.
    #  다만 걷는 쪽이 넘치는 편이 모자란 것보다 안전하므로 판단은 하지 않고
    #  링크되는 집합만 정확히 고른다.)
    $directories = Get-ChildItem -LiteralPath $external_root -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like '*crate+crates__*' -and $_.Name -notlike '*crate+crates' } |
        Sort-Object Name
    foreach ($directory in $directories) {
        $crate = ($directory.Name -split 'crates__')[-1]
        $license_files = Get-ChildItem -LiteralPath $directory.FullName -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^(LICENSE|COPYING|NOTICE)' } |
            Sort-Object Name
        foreach ($license_file in $license_files) {
            $entries.Add(@{
                    name = "Rust crate: $crate ($($license_file.Name))"
                    path = $license_file.FullName
                })
        }
    }
    if ($entries.Count -eq 0) {
        throw "No crate licenses were found under: $external_root"
    }
    return $entries.ToArray()
}

# Rust 표준 라이브러리의 고지다.
# 원문이 html뿐이라 NOTICE.md에 본문으로 싣지 못한다 — 파일로 옮기고 가리킨다.
#
# 가져오는 것은 `COPYRIGHT-library.html`(0.43 MB) **하나**다.
# 같은 자리의 `COPYRIGHT.html`(11.8 MB)은 rustc·cargo까지 포함한 도구사슬 전체의
# 고지인데, 우리가 배포하는 것은 컴파일된 라이브러리 코드뿐이라 그쪽은 배포물에
# 들어가지 않는다. Rust 프로젝트가 그 경계로 파일을 나눠 두었다.
function Copy-RustRuntimeNotice {
    param([string]$external_root, [string]$package_root)

    # 대상 도구사슬 저장소(…__stable_tools, Windows에서는 줄인 이름 rw-…_tools)의 것이 먼저다.
    # rust_host_tools는 rules_rust의 도구용이라 rustc 판번이 다르다 (refresh_rust_licenses.ps1).
    $documents = Get-ChildItem -LiteralPath $external_root -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like '*rust_host_tools*' -or $_.Name -like '*__stable_tools' -or $_.Name -like '*rust+rw-*_tools' } |
        Sort-Object { $_.Name -like '*rust_host_tools*' }, Name |
        ForEach-Object { Join-Path $_.FullName 'share\doc\rust' } |
        Where-Object { Test-Path -LiteralPath $_ } |
        Select-Object -First 1
    if (-not $documents) {
        throw @"
The Rust standard library notices were not found under: $external_root
Expected: <rust_host_tools>/share/doc/rust/COPYRIGHT.html
The static archive links the Rust standard library, so its notice is required.
"@
    }

    $notice_directory = Join-Path $package_root 'licenses\rust'
    New-Item -ItemType Directory -Force -Path $notice_directory | Out-Null
    $name = 'COPYRIGHT-library.html'
    $source = Join-Path $documents $name
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        throw "The Rust library notice was not found: $source"
    }
    Copy-Item -LiteralPath $source -Destination $notice_directory -Force
    return "licenses/rust/$name"
}

# rust 아카이브에서 뺄 C/C++ 멤버를 고른다.
#
# Bazel의 rust_static_library는 rust 코드만이 아니라 그것이 의존하는 C++ 오브젝트까지
# 담는다 — //rust/common:ffi_utils가 //:core를 끌어와 Skia core가 통째로 다시
# 컴파일되어 들어 있다 (Skia 157 Android에서 650개, Windows에서 490개). 같은 정의가
# libskia.a·skia.lib에 있으므로 Android 소비자는 --allow-multiple-definition을 줘야
# 했고, 어느 정의가 쓰일지가 링크 순서에 달려 있었다 (docs/skia-build.md 8.5).
#
# 고르는 규칙 (멤버 단위, 기호표로만 판정한다):
#   - rust 코드(*.rcgu.o)와 오브젝트가 아닌 멤버(Windows의 import 오브젝트)는 남긴다.
#   - C/C++ 멤버는, 그것만 정의하는 전역 기호(강한 것이든 약한 것이든)를 남는 멤버나
#     다른 아카이브의 누구도 찾지 않으면 뺀다. 다른 곳에도 있는 기호만 정의하는 멤버,
#     그리고 아무도 찾지 않는 것(옛 libc++ 내부 같은)만 정의하는 멤버가 그것이다.
#   - 남는 멤버가 찾는 기호를 뺀 멤버만 갖고 있으면 그 멤버를 되살린다 (고정점).
# "다른 곳"은 패키지의 다른 아카이브와, Android에서는 소비자가 늘 링크하는 NDK의
# libc++·libc++abi·compiler-rt builtins다. mac에서는 패키지의 다른 아카이브뿐이다 —
# libc++는 dylib이라 정적 사본과 겹쳐도 링크가 깨지지 않는다.
function Get-RedundantRustMembers {
    param([string]$nm, [string]$archive, [string[]]$others)

    $strong_kinds = 'TDBRSCG'
    function Read-Symbols([string]$path, [string]$mode) {
        $table = @{}
        $prefix = $path + ':'
        foreach ($line in (& $nm $mode '--extern-only' '--print-file-name' '--no-sort' $path 2>$null)) {
            if (-not $line.StartsWith($prefix)) {
                continue
            }
            $split = $line.LastIndexOf(': ')
            if ($split -le $prefix.Length) {
                continue
            }
            $member = $line.Substring($prefix.Length, $split - $prefix.Length)
            $fields = $line.Substring($split + 2).Split(' ', [StringSplitOptions]::RemoveEmptyEntries)
            # Mach-O에서 --undefined-only는 형 글자 없이 이름만 적는다 ("member.o: _name").
            # ELF·COFF는 "U name"이다. 이름 하나뿐이면 미정의로 읽는다 — 그러지 않으면 mac에서
            # 미정의 기호를 하나도 못 읽어, rust 코드가 찾는 cxx 브리지 멤버까지 걷는다.
            if ($fields.Count -eq 1 -and $mode -eq '--undefined-only') {
                $fields = @('U', $fields[0])
            }
            if ($fields.Count -lt 2) {
                continue
            }
            if (-not $table.ContainsKey($member)) {
                $table[$member] = @{}
            }
            $table[$member][$fields[-1]] = $fields[-2]
        }
        return $table
    }

    $elsewhere = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $wanted_elsewhere = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($other in $others) {
        foreach ($symbols in (Read-Symbols $other '--defined-only').Values) {
            foreach ($name in $symbols.Keys) { [void]$elsewhere.Add($name) }
        }
        foreach ($symbols in (Read-Symbols $other '--undefined-only').Values) {
            foreach ($name in $symbols.Keys) { [void]$wanted_elsewhere.Add($name) }
        }
    }
    $defined = Read-Symbols $archive '--defined-only'
    $undefined = Read-Symbols $archive '--undefined-only'
    $members = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($key in @($defined.Keys) + @($undefined.Keys)) { [void]$members.Add($key) }

    $removable = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($member in $members) {
        if ($member.EndsWith('.rcgu.o') -or -not ($member.EndsWith('.o') -or $member.EndsWith('.obj'))) {
            continue
        }
        if ($defined.ContainsKey($member)) {
            [void]$removable.Add($member)
        }
    }
    do {
        $changed = $false
        $wanted = [System.Collections.Generic.HashSet[string]]::new($wanted_elsewhere, [StringComparer]::Ordinal)
        foreach ($member in $members) {
            if (-not $removable.Contains($member) -and $undefined.ContainsKey($member)) {
                foreach ($name in $undefined[$member].Keys) { [void]$wanted.Add($name) }
            }
        }
        foreach ($member in @($removable)) {
            foreach ($name in $defined[$member].Keys) {
                if (-not $elsewhere.Contains($name) -and $wanted.Contains($name)) {
                    [void]$removable.Remove($member)
                    $changed = $true
                    break
                }
            }
        }
    } while ($changed)

    # 남는 멤버끼리, 그리고 다른 아카이브와 강한 정의가 겹치면 --allow-multiple-definition이
    # 여전히 필요하다. 센 값을 돌려 패키징 로그에 남긴다.
    $strong_duplicates = 0
    foreach ($member in $members) {
        if ($removable.Contains($member) -or -not $defined.ContainsKey($member)) {
            continue
        }
        foreach ($entry in $defined[$member].GetEnumerator()) {
            if ($strong_kinds.Contains($entry.Value) -and $elsewhere.Contains($entry.Key)) {
                $strong_duplicates++
            }
        }
    }
    return [pscustomobject]@{ remove = $removable; kept = $members.Count - $removable.Count; strong_duplicates = $strong_duplicates }
}

# Bazel 아카이브의 디버그 정보를 걷는다 (아래 4단계의 주석).
#
# Android(ELF)는 llvm-objcopy가 아카이브를 통째로 받는다. Windows는 그러지 못한다 —
# Rust 표준 라이브러리가 넣는 짧은 import 오브젝트(bcryptprimitives.dll 등 넷)를
# llvm-objcopy가 읽지 못해 "unsupported object file format"으로 멈춘다. 그래서
# 멤버로 갈라 COFF 오브젝트만 걷고, 나머지는 그대로 두고, 원래 순서로 다시 묶는다.
# 심볼 표는 llvm-ar가 새로 쓴다.
#
# **멤버 이름을 지킨다.** 처음에는 겹치는 이름(같은 DLL의 import 오브젝트가 여러
# 번 든다)을 피하려고 번호를 붙여 묶었는데, 그 아카이브에 MSVC로 링크한 실행
# 파일이 시작하자마자 access violation으로 죽었다. 걷지 않고 다시 묶기만 해도 같았고,
# 이름(경로를 뗀 것)을 그대로 두고 묶으면 걷은 것까지 돈다 (2026-10-02,
# bench_skia.ps1로 링크하고 실행해 확인). 어느 멤버의 이름이 문제인지는 가르지
# 않았다. 그래서 멤버마다 번호 디렉터리를 두고 그 안에 원래 이름으로 떨어뜨린다.
#
# mac(Mach-O)도 llvm-objcopy가 아카이브를 통째로 받는다. 다만 Xcode에는 그것이 없고, Xcode의
# `strip -S`는 쓸 수 없다 — 디버그 정보와 함께 rust 기호 이름의 `.llvm.<해시>` 꼬리까지 떼어,
# 서로 다른 codegen unit의 내부 기호 둘이 같은 이름이 되고 소비자의 ld가 "duplicate symbol"을
# 낸다 (2026-11-24, Xcode 27.2 실측). 그래서 llvm-objcopy는 Resolve-MacObjcopy가 찾고, 멤버
# 빼기와 심볼 표 다시 쓰기는 Xcode의 ar·ranlib로 한다.
function Resolve-MacObjcopy {
    if ($ObjcopyPath) {
        if (-not (Test-Path -LiteralPath $ObjcopyPath -PathType Leaf)) {
            throw "-ObjcopyPath was not found: $ObjcopyPath"
        }
        return (Resolve-Path -LiteralPath $ObjcopyPath).Path
    }
    # Bazel의 mac 도구사슬이 받는 clang 꾸러미(clang_mac)에 들어 있다. rust 갈래를 세운 기계라면
    # 그 output base에 있다.
    $bazelisk = $BazeliskPath
    if (-not $bazelisk) {
        $local = Join-Path $repository_root 'third_party/skia-tools/bazelisk'
        $bazelisk = if (Test-Path -LiteralPath $local -PathType Leaf) { $local }
        else { (Get-Command -Name 'bazelisk' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
    }
    if ($bazelisk) {
        Push-Location $skia_root
        try {
            $output_base = "$(& $bazelisk info output_base 2>$null)".Trim()
        }
        finally {
            Pop-Location
        }
        if ($LASTEXITCODE -eq 0 -and $output_base) {
            $found = Get-ChildItem -LiteralPath (Join-Path $output_base 'external') -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like '*clang_mac*' } |
                ForEach-Object { Join-Path $_.FullName 'bin/llvm-objcopy' } |
                Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
                Select-Object -First 1
            if ($found) {
                return $found
            }
        }
    }
    $command = Get-Command -Name 'llvm-objcopy' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) {
        return $command.Source
    }
    throw @"
llvm-objcopy was not found. Xcode does not ship one, and Xcode's strip -S cannot be
used on the rust archives (it renames their symbols; see Invoke-ArchiveStrip).

Do one of these:
  1. Build with build_skia.ps1 -RustPng on this Mac first; Bazel's clang package
     (external/*clang_mac*/bin/llvm-objcopy) is then found through bazelisk.
  2. Pass -ObjcopyPath <any LLVM's llvm-objcopy>.
"@
}

# DWARF와 함께 내장 bitcode(__LLVM,__bitcode·__cmdline)를 걷는다. Rust 표준 라이브러리의
# 오브젝트가 rustc의 LTO를 위해 bitcode를 담고 나온다 (Release rust 아카이브의 3분의 2).
# Xcode 14부터 ld는 그것을 읽지 않고, 남겨 두면 llvm-nm이 Mach-O 기호표 대신 bitcode의
# 기호를 읽어 Get-RedundantRustMembers가 미정의 기호 몇을 못 본다.
function Invoke-MacObjcopy {
    param([string]$objcopy, [string]$source, [string]$destination)

    & $objcopy --strip-debug --remove-section=__LLVM,__bitcode --remove-section=__LLVM,__cmdline $source $destination
    if ($LASTEXITCODE -ne 0) {
        throw "llvm-objcopy --strip-debug failed on: $source"
    }
}

function Invoke-ArchiveStrip {
    param([string]$source, [string]$destination, [string]$objcopy, [string[]]$drop = @())

    if ($is_apple) {
        # 4단계가 이미 Invoke-MacObjcopy로 걷어 $destination에 두었다. 남은 것은 멤버 빼기다.
        if ($source -ne $destination) {
            Invoke-MacObjcopy -objcopy $objcopy -source $source -destination $destination
        }
        $tools = Split-Path -Parent "$(& xcrun --find ar)".Trim()
        # Apple의 ar·ranlib는 고친 아카이브의 멤버 머리와 심볼 표에 지금 시각을 적는다. 그러면
        # 같은 빌드를 다시 싼 zip의 해시가 바뀐다 (Get-PackageTimestamp의 약속). ZERO_AR_DATE가
        # 그 시각을 0으로 둔다 — Xcode의 libtool·ar·ranlib가 읽는 환경 변수다.
        $previous_zero_ar_date = $env:ZERO_AR_DATE
        $env:ZERO_AR_DATE = '1'
        try {
            if ($drop) {
                # 멤버 이름은 아카이브 안에서 겹치지 않는다 (Get-RedundantRustMembers가 고른 것).
                # Apple ar는 응답 파일을 받지 않아 몇백 개씩 나눠 넘긴다.
                for ($index = 0; $index -lt $drop.Count; $index += 200) {
                    $chunk = @($drop[$index..([Math]::Min($index + 199, $drop.Count - 1))])
                    & (Join-Path $tools 'ar') d $destination @chunk
                    if ($LASTEXITCODE -ne 0) {
                        throw "ar d failed on: $destination"
                    }
                }
            }
            & (Join-Path $tools 'ranlib') -no_warning_for_no_symbols $destination 2>$null
            if ($LASTEXITCODE -ne 0) {
                & (Join-Path $tools 'ranlib') $destination
                if ($LASTEXITCODE -ne 0) {
                    throw "ranlib failed on: $destination"
                }
            }
        }
        finally {
            $env:ZERO_AR_DATE = $previous_zero_ar_date
        }
        return
    }

    if ($is_android) {
        & $objcopy --strip-debug $source $destination
        if ($LASTEXITCODE -ne 0) {
            throw "llvm-objcopy --strip-debug failed on: $source"
        }
        if ($drop) {
            # 멤버 이름은 아카이브 안에서 겹치지 않는다 (Get-RedundantRustMembers가 고른 것).
            $ar = Join-Path (Split-Path -Parent $objcopy) 'llvm-ar'
            $response = [System.IO.Path]::GetTempFileName()
            try {
                [System.IO.File]::WriteAllLines($response, $drop)
                & $ar d $destination "@$response"
                if ($LASTEXITCODE -ne 0) {
                    throw "llvm-ar d failed on: $destination"
                }
            }
            finally {
                Remove-Item -LiteralPath $response -Force -ErrorAction SilentlyContinue
            }
        }
        return
    }

    if (-not ('SkiaArchiveMembers' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

public static class SkiaArchiveMembers {
    // GNU·COFF ar의 멤버를 순서대로 파일로 떨어뜨린다. 심볼 표("/", "/SYM64/")와
    // 긴 이름 표("//")는 뺀다. 멤버마다 "번호/원래이름"에 두어 이름이 겹쳐도 된다.
    public static string[] Extract(string path, string directory) {
        byte[] data = File.ReadAllBytes(path);
        if (Encoding.ASCII.GetString(data, 0, 8) != "!<arch>\n") {
            throw new InvalidDataException("not an ar archive: " + path);
        }
        List<string> files = new List<string>();
        byte[] names = new byte[0];
        long offset = 8;
        int index = 0;
        while (offset + 60 <= data.Length) {
            string name = Encoding.ASCII.GetString(data, (int)offset, 16).TrimEnd(' ');
            long size = long.Parse(Encoding.ASCII.GetString(data, (int)offset + 48, 10).Trim());
            long body = offset + 60;
            if (name == "//") {
                names = new byte[size];
                Array.Copy(data, body, names, 0, size);
            } else if (name != "/" && name != "/SYM64/") {
                if (name.StartsWith("/") && name.Length > 1 && char.IsDigit(name[1])) {
                    int start = int.Parse(name.Substring(1));
                    int end = start;
                    while (end < names.Length && names[end] != 0 && names[end] != (byte)'\n') { end++; }
                    name = Encoding.ASCII.GetString(names, start, end - start);
                }
                name = name.TrimEnd('/');
                string leaf = Path.GetFileName(name.Replace('\\', '/'));
                foreach (char c in Path.GetInvalidFileNameChars()) { leaf = leaf.Replace(c, '_'); }
                string slot = Path.Combine(directory, string.Format("{0:D5}", index++));
                Directory.CreateDirectory(slot);
                string file = Path.Combine(slot, leaf);
                byte[] member = new byte[size];
                Array.Copy(data, body, member, 0, size);
                File.WriteAllBytes(file, member);
                files.Add(file);
            }
            offset = body + size + (size & 1);
        }
        return files.ToArray();
    }

    // x64 COFF 오브젝트인가. 짧은 import 오브젝트는 0000 ffff로 시작한다.
    public static bool IsCoffObject(string file) {
        using (FileStream stream = File.OpenRead(file)) {
            int a = stream.ReadByte();
            int b = stream.ReadByte();
            return a == 0x64 && b == 0x86;
        }
    }
}
'@
    }

    $work = Join-Path ([System.IO.Path]::GetTempPath()) ('skia-prep-strip-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $work | Out-Null
    try {
        # llvm-nm은 Windows 멤버를 Bazel의 경로째(bazel-out/.../SkRegion.o) 적고, 여기서는 풀어 낸
        # 파일 이름으로 본다. 파일 이름은 이 아카이브 안에서 겹치지 않는다 (import 오브젝트는
        # 고르지 않는다).
        $dropped = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($name in $drop) { [void]$dropped.Add([System.IO.Path]::GetFileName($name.Replace('\', '/'))) }
        $members = @([SkiaArchiveMembers]::Extract($source, $work) |
                Where-Object { -not $dropped.Contains([System.IO.Path]::GetFileName($_)) })
        foreach ($member in $members) {
            if ([SkiaArchiveMembers]::IsCoffObject($member)) {
                & $objcopy --strip-debug $member
                if ($LASTEXITCODE -ne 0) {
                    throw "llvm-objcopy --strip-debug failed on a member of $source : $member"
                }
            }
        }
        $ar = Join-Path (Split-Path -Parent $objcopy) 'llvm-ar.exe'
        $response = Join-Path $work 'members.rsp'
        [System.IO.File]::WriteAllLines($response, @($members | ForEach-Object { '"{0}"' -f ($_ -replace '\\', '/') }))
        if (Test-Path -LiteralPath $destination) {
            Remove-Item -LiteralPath $destination -Force
        }
        & $ar rcs --format=coff $destination "@$response"
        if ($LASTEXITCODE -ne 0) {
            throw "llvm-ar failed to rebuild: $destination"
        }
    }
    finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------------------------------------------------------------------------
# 1. 구성별 산출물을 확인하고 png 갈래를 정한다.
# ---------------------------------------------------------------------------
if ($PackageRevision) {
    $package_revision = $PackageRevision
}
$configurations = @($Configuration | Sort-Object -Unique)
$builds = [System.Collections.Generic.List[hashtable]]::new()
$png_codec = ''
$toolchain_record = $null

# Android 패키지를 컴파일한 NDK의 호스트 prebuilt다 (build_skia.ps1이 toolchain.json의
# ndk_host에 적는다). 그 값이 없던 기록은 Linux에서 세운 것이다.
function Get-NdkHost {
    $property = $toolchain_record.PSObject.Properties['ndk_host']
    if ($property -and $property.Value) { "$($property.Value)" } else { 'linux-x86_64' }
}

function Get-NdkPrebuilt {
    Join-Path "$($toolchain_record.ndk)" ('toolchains/llvm/prebuilt/' + (Get-NdkHost))
}
foreach ($name in $configurations) {
    $build_directory = Join-Path $skia_root `
        ('out\skia-ui-{0}{1}{2}' -f $target_part, $name.ToLowerInvariant(), $OutputSuffix)
    $arguments_file = Join-Path $build_directory 'args.gn'
    if (-not (Test-Path -LiteralPath $arguments_file -PathType Leaf)) {
        throw @"
The Skia $name build was not found: $build_directory
Build it first: scripts\build_skia.ps1 -Target $Target -Configuration $name
"@
    }

    # 무엇으로 컴파일했는지다. build_skia.ps1이 적어 둔다.
    # png 갈래와 같은 이유로 구성마다 어긋나면 안 된다 — 한 패키지 안의 Debug와
    # Release가 서로 다른 컴파일러에서 나오면 소비자가 보는 성능이 구성에 따라
    # 달라지고, 그것을 args.gn으로는 알 수 없다.
    $toolchain_file = Join-Path $build_directory 'toolchain.json'
    if (-not (Test-Path -LiteralPath $toolchain_file -PathType Leaf)) {
        throw @"
The Skia $name build has no toolchain.json: $build_directory
It records which compiler produced these archives, and the package needs it.
Re-run: scripts\build_skia.ps1 -Target $Target -Configuration $name
"@
    }
    $toolchain = Get-Content -Raw -LiteralPath $toolchain_file | ConvertFrom-Json
    if ($toolchain_record -and $toolchain.compiler_version -ne $toolchain_record.compiler_version) {
        throw @"
The Skia builds were made with different compilers
(already seen: $($toolchain_record.compiler_version), $name : $($toolchain.compiler_version)).
Build both with the same one.
"@
    }
    $toolchain_record = $toolchain

    $codec = Get-PngCodec -arguments_file $arguments_file
    if ($png_codec -and $codec -ne $png_codec) {
        throw @"
The Skia builds use different png codecs (already seen: $png_codec, $name : $codec).
Build both the same way - give -RustPng to both or to neither.
"@
    }
    $png_codec = $codec

    $required = $components + $(if ($codec -eq 'rust') { $rust_png_components } else { $libpng_components })
    foreach ($component in $required) {
        if (-not (Test-Path -LiteralPath (Join-Path $build_directory $component) -PathType Leaf)) {
            throw @"
A Skia $name build output is missing: $build_directory\$component
Build it first: scripts\build_skia.ps1 -Target $Target -Configuration $name
"@
        }
    }

    $builds.Add(@{
            name      = $name
            directory = $build_directory
            arguments = $arguments_file
            toolchain = $toolchain_file
            required  = $required
        })
}

Write-Output "Skia root      : $skia_root"
Write-Output "Target         : $Target"
Write-Output "Configurations : $($configurations -join ', ')"
Write-Output "png codec      : $png_codec"
if ($is_ios) {
    Write-Output ("toolchain      : {0}, Xcode {1}, iOS SDK {2}{3}, deployment target {4}, rust bridge {5}" -f
        $toolchain_record.compiler_version, $toolchain_record.xcode_version, $toolchain_record.ios_sdk,
        $(if ($toolchain_record.ios_simulator) { ' (simulator)' } else { '' }),
        $toolchain_record.ios_deployment_target, $toolchain_record.rust_bridge_compiler_version)
}
elseif ($is_mac) {
    Write-Output ("toolchain      : {0}, Xcode {1}, macOS SDK {2}, deployment target {3}, rust bridge {4}" -f
        $toolchain_record.compiler_version, $toolchain_record.xcode_version, $toolchain_record.macos_sdk,
        $toolchain_record.macos_deployment_target, $toolchain_record.rust_bridge_compiler_version)
}
elseif ($is_android) {
    Write-Output ("toolchain      : clang, NDK r{0}, ndk_api {1}, rust bridge NDK r{2}" -f
        $toolchain_record.ndk_revision, $toolchain_record.ndk_api, $toolchain_record.rust_bridge_ndk_revision)
}
else {
    Write-Output ("toolchain      : {0} ({1}), MSVC {2}, Windows SDK {3}" -f $toolchain_record.compiler,
        $toolchain_record.compiler_version, $toolchain_record.msvc_version, $toolchain_record.windows_sdk)
}
Write-Output "package rev    : r$package_revision"
Write-Output "Destination    : $Destination"

# ---------------------------------------------------------------------------
# 2. 패키지 디렉터리를 새로 만든다.
# ---------------------------------------------------------------------------
if (Test-Path -LiteralPath $Destination) {
    Remove-Item -LiteralPath $Destination -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
$package_root = (Resolve-Path -LiteralPath $Destination).Path

# ---------------------------------------------------------------------------
# 3. 헤더.
# ---------------------------------------------------------------------------
$include_target = Join-Path $package_root 'include'
New-Item -ItemType Directory -Force -Path $include_target | Out-Null
$include_source = Join-Path $skia_root 'include'
foreach ($item in Get-ChildItem -LiteralPath $include_source -Force) {
    if ($item.PSIsContainer -and $item.Name -eq 'third_party' -and -not $IncludeVendorHeaders) {
        continue
    }
    Copy-Item -LiteralPath $item.FullName -Destination $include_target -Recurse -Force
}
New-Item -ItemType Directory -Force -Path (Join-Path $package_root 'modules') | Out-Null
Copy-Item -LiteralPath (Join-Path $skia_root 'modules\skcms') `
    -Destination (Join-Path $package_root 'modules\skcms') -Recurse -Force

# 모듈 헤더와, 그것들이 따옴표 include로 여는 것 전부.
#
# 모듈의 공개 헤더는 Skia 내부 헤더를 연다 — SkSVGDOM.h가 SkSVGIDMapper.h를 거쳐
# src/core/SkTHash.h를, SkResources.h도 그것을 연다. 그래서 새로 실은 헤더에서 시작해
# include를 따라가며 패키지에 없는 것을 Skia 트리에서 가져온다. include/는 이미 통째로
# 실었으므로 따라가지 않는다(따라가면 조건부 include까지 끌려온다). 트리에 없는 이름
# (SkUserConfig.h처럼 include 경로로 찾는 것)은 건너뛴다.
$header_queue = [System.Collections.Generic.Queue[string]]::new()
foreach ($relative in $module_header_directories) {
    $source_directory = Join-Path $skia_root $relative
    $target_directory = Join-Path $package_root $relative
    New-Item -ItemType Directory -Force -Path $target_directory | Out-Null
    foreach ($file in Get-ChildItem -LiteralPath $source_directory -File -Filter '*.h') {
        Copy-Item -LiteralPath $file.FullName -Destination $target_directory -Force
        $header_queue.Enqueue(($relative + '/' + $file.Name))
    }
}
foreach ($relative in $module_header_files) {
    # $target이라 부르지 않는다 — PowerShell 이름은 대소문자를 가리지 않아 -Target과 겹친다.
    $header_file = Join-Path $package_root $relative
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $header_file) | Out-Null
    Copy-Item -LiteralPath (Join-Path $skia_root $relative) -Destination $header_file -Force
    $header_queue.Enqueue($relative)
}
$followed = [System.Collections.Generic.HashSet[string]]::new()
$private_headers = [System.Collections.Generic.List[string]]::new()
while ($header_queue.Count -gt 0) {
    $relative = $header_queue.Dequeue()
    if (-not $followed.Add($relative)) {
        continue
    }
    $text = Get-Content -Raw -LiteralPath (Join-Path $package_root $relative)
    foreach ($match in [regex]::Matches($text, '(?m)^\s*#\s*include\s+"([^"]+)"')) {
        $included = $match.Groups[1].Value
        if ($included.StartsWith('include/') -or $followed.Contains($included)) {
            continue
        }
        $source = Join-Path $skia_root $included
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            continue
        }
        $header_file = Join-Path $package_root $included
        if (-not (Test-Path -LiteralPath $header_file -PathType Leaf)) {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $header_file) | Out-Null
            Copy-Item -LiteralPath $source -Destination $header_file -Force
            $private_headers.Add($included)
        }
        $header_queue.Enqueue($included)
    }
}
Write-Output ('headers        : include, modules/skcms, {0} module include dirs, {1} private headers they open' -f
    $module_header_directories.Count, $private_headers.Count)
foreach ($header in ($private_headers | Sort-Object)) {
    Write-Output "                 + $header"
}

# ---------------------------------------------------------------------------
# 4. 산출물.
# ---------------------------------------------------------------------------
$configuration_records = [ordered]@{}
foreach ($build in $builds) {
    $package_build_directory = Join-Path $package_root ('out\skia-ui-{0}' -f $build.name.ToLowerInvariant())
    New-Item -ItemType Directory -Force -Path $package_build_directory | Out-Null
    $published_arguments = Join-Path $package_build_directory 'args.gn'
    # build_skia.ps1이 args에 덧붙인 것 중 **생산자 기계의 경로**가 있다 — Android의
    # ndk, 그리고 대상마다의 -ffile-prefix-map 앞쪽(저장소·Skia 트리, mac은 Xcode도). 그 경로 자체를
    # 이름으로 바꿔 싣는다. 줄을 지우지 않는 것은 gn이 긴 값을 여러 줄로 접어 쓰기
    # 때문이고, 바꾼 뒤에도 무엇을 어디로 옮겼는지는 남는다. 긴 경로부터 바꾼다
    # (Skia 트리가 저장소 안에 있다). GN 문자열 안에서는 슬래시로 적혀 있다.
    # clang_win(Program Files 아래)은 사용자 이름이 없어 그대로 둔다.
    $arguments_text = Get-Content -Raw -LiteralPath $build.arguments
    $machine_paths = [ordered]@{}
    if ($is_android) {
        $machine_paths["$($toolchain_record.ndk)"] = "<android-ndk r$($toolchain_record.ndk_revision)>"
    }
    # mac의 prefix map에는 Xcode의 자리가 든다. ~/Applications에 둔 Xcode라면 사용자 이름이다.
    if ($is_apple) {
        $developer = "$(& xcode-select -p 2>$null)".Trim()
        if ($developer) {
            $machine_paths[$developer] = "<xcode $($toolchain_record.xcode_version)>"
        }
    }
    foreach ($pair in @(@($skia_root, '<skia>'), @($repository_root, '<skia-prep>'))) {
        $machine_paths[$pair[0]] = $pair[1]
        $machine_paths[($pair[0] -replace '\\', '/')] = $pair[1]
    }
    foreach ($path in ($machine_paths.Keys | Where-Object { $_ } | Sort-Object Length -Descending)) {
        $arguments_text = $arguments_text.Replace($path, $machine_paths[$path])
    }
    [System.IO.File]::WriteAllText($published_arguments, $arguments_text)
    # args.gn 옆에 toolchain.json도 싣는다. 소비자가 configure 시점에 읽는 구성
    # 계약이 args.gn 하나였는데, 그것은 무엇으로 컴파일했는지를 적지 못한다.
    #
    # 그대로 베끼지 않고 `clang_win`·`ndk`를 뺀다. 둘 다 **생산자 기계의 경로**이고,
    # 소비자에게는 뜻이 없으며, LLVM을 사람 디렉터리에 둔 기계에서는 사용자
    # 이름까지 공개 릴리스 자산에 실려 나간다. 컴파일러가 무엇이고 판번이
    # 얼마인가는 남는다 — 소비자에게 필요한 것은 그쪽이다.
    $build_toolchain = Get-Content -Raw -LiteralPath $build.toolchain | ConvertFrom-Json
    $published = [ordered]@{}
    foreach ($property in $build_toolchain.PSObject.Properties) {
        if ($property.Name -notin @('clang_win', 'ndk')) {
            $published[$property.Name] = $property.Value
        }
    }
    Set-Content -LiteralPath (Join-Path $package_build_directory 'toolchain.json') `
        -Value ($published | ConvertTo-Json -Depth 4) -Encoding UTF8

    # Bazel이 세운 아카이브(rust 갈래의 둘)는 **디버그 정보를 걷어 싣는다.** 그
    # 오브젝트의 디버그 정보가 Bazel 출력 자리의 절대 경로(_bazel_<사용자>)를 적어
    # 사용자 이름이 박힌다 — Android Release에서 449개 오브젝트, Windows Debug에서도
    # (Bazel이 c:\users\<사용자>로 소문자로 적는다). 2026-10-02 실측. GN이 세운
    # 아카이브는 build_skia.ps1의 prefix map이 막는다. Bazel 쪽은 그 인자를 넘길
    # 자리가 없어 여기서 걷는다. 심볼은 그대로라 링크에는 영향이 없다. 크기와
    # 해시는 실린 파일의 것을 적는다.
    $strip_components = @()
    $objcopy = ''
    if ($png_codec -eq 'rust') {
        $strip_components = $rust_png_components
        $objcopy = if ($is_apple) {
            Resolve-MacObjcopy
        }
        elseif ($is_android) {
            Join-Path (Get-NdkPrebuilt) 'bin/llvm-objcopy'
        }
        elseif ("$($toolchain_record.clang_win)") {
            Join-Path "$($toolchain_record.clang_win)" 'bin\llvm-objcopy.exe'
        }
        else {
            ''
        }
        if (-not $objcopy -or -not (Test-Path -LiteralPath $objcopy -PathType Leaf)) {
            throw "llvm-objcopy was not found next to the compiler that built this package: $objcopy"
        }
    }
    $files = [ordered]@{}
    foreach ($component in ($build.required | Sort-Object)) {
        $source = Join-Path $build.directory $component
        $published_file = Join-Path $package_build_directory $component
        if ($component -in $strip_components) {
            $drop = @()
            # mac은 먼저 걷고 나서 고른다 (Invoke-ArchiveStrip의 주석). 걷기 전에는 Xcode의
            # llvm-nm이 내장 bitcode의 기호를 읽어 Mach-O 기호표와 다른 것을 본다.
            if ($is_apple) {
                Invoke-MacObjcopy -objcopy $objcopy -source $source -destination $published_file
                $source = $published_file
            }
            if ($component -eq 'librust_png_ffi_rs.a') {
                $nm = if ($is_apple) { "$(& xcrun --find llvm-nm)".Trim() }
                else { Join-Path (Split-Path -Parent $objcopy) $(if ($is_android) { 'llvm-nm' } else { 'llvm-nm.exe' }) }
                $others = @($build.required | Where-Object { $_ -ne $component } |
                        ForEach-Object { Join-Path $build.directory $_ })
                if ($is_android) {
                    $prebuilt = Get-NdkPrebuilt
                    $sysroot_lib = Join-Path $prebuilt 'sysroot/usr/lib/aarch64-linux-android'
                    $others += @((Join-Path $sysroot_lib 'libc++_static.a'), (Join-Path $sysroot_lib 'libc++abi.a'))
                    $others += @(Get-ChildItem -LiteralPath (Join-Path $prebuilt 'lib/clang') -Directory |
                            ForEach-Object { Join-Path $_.FullName 'lib/linux/libclang_rt.builtins-aarch64-android.a' } |
                            Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1)
                }
                $redundant = Get-RedundantRustMembers -nm $nm -archive $source -others $others
                $drop = @($redundant.remove)
                Write-Output ('rust archive   : {0} {1} C/C++ members also defined elsewhere dropped, {2} kept, {3} strong duplicates left' -f
                    $build.name, $drop.Count, $redundant.kept, $redundant.strong_duplicates)
            }
            Invoke-ArchiveStrip -source $source -destination $published_file -objcopy $objcopy -drop $drop
        }
        else {
            Copy-Item -LiteralPath $source -Destination $package_build_directory -Force
        }
        $files[$component] = [ordered]@{
            size   = (Get-Item -LiteralPath $published_file).Length
            sha256 = Get-FileHashText -path $published_file
        }
    }
    $configuration_records[$build.name] = [ordered]@{
        args_sha256 = Get-FileHashText -path $published_arguments
        files       = $files
    }
    $total = ($build.required | ForEach-Object { (Get-Item -LiteralPath (Join-Path $package_build_directory $_)).Length } |
        Measure-Object -Sum).Sum
    Write-Output ('libraries      : {0,-8} {1,3} files, {2:N1} MB' -f $build.name, $build.required.Count, ($total / 1MB))
}

# ---------------------------------------------------------------------------
# 5. 고지.
# ---------------------------------------------------------------------------
Copy-Item -LiteralPath (Join-Path $skia_root 'LICENSE') -Destination $package_root -Force

$notices = [System.Collections.Generic.List[hashtable]]::new()
foreach ($entry in $common_notices) { $notices.Add($entry) }
$rust_document = ''
if ($png_codec -eq 'rust') {
    $external_root = Resolve-RustLicenseRoot
    Write-Output "rust notices   : $external_root"
    foreach ($entry in (Get-RustCrateNotice -external_root $external_root)) { $notices.Add($entry) }
    $rust_document = Copy-RustRuntimeNotice -external_root $external_root -package_root $package_root
}
# Android에서는 libpng·zlib이 png 갈래와 무관하게 들어 있으므로(freetype의 의존)
# 고지도 언제나 싣는다.
if ($png_codec -ne 'rust' -or $is_android) {
    foreach ($entry in $libpng_notices) { $notices.Add($entry) }
}
# cpu-features는 NDK의 소스를 Skia가 컴파일한 것이라 원문도 NDK에 있다.
# 그 자리는 build_skia.ps1이 toolchain.json에 적어 둔 ndk다 (발행본에서는 뺀다).
if ($is_android) {
    $ndk_root = "$($toolchain_record.ndk)"
    if (-not $ndk_root) {
        throw 'toolchain.json has no ndk path, so the cpu-features notice cannot be read. Rebuild with build_skia.ps1.'
    }
    $notices.Add(@{
            id   = 'cpu-features'
            name = 'Android NDK cpu-features'
            path = (Join-Path $ndk_root 'sources/android/cpufeatures/NOTICE')
        })
}

$missing = @($notices | Where-Object { -not (Test-Path -LiteralPath $_.path -PathType Leaf) })
if ($missing) {
    throw @"
A third-party licence file is missing:
  $(($missing | ForEach-Object { $_.path }) -join "`n  ")
The externals junctions are made by build_skia.ps1, so build Skia first.
"@
}

$notice_text = [System.Text.StringBuilder]::new()
[void]$notice_text.AppendLine('# Third-party notices')
[void]$notice_text.AppendLine()
[void]$notice_text.AppendLine('이 패키지의 정적 라이브러리에 들어간 제3자 구성요소의 라이선스 원문이다.')
[void]$notice_text.AppendLine('원문은 Skia 소스 트리와 그 external, 그리고 rust 갈래의 경우 Bazel이 받아 둔')
[void]$notice_text.AppendLine('crate에서 그대로 읽었다.')
[void]$notice_text.AppendLine()
[void]$notice_text.AppendLine('이 패키지는 Google과 무관한 비공식 빌드다. Skia의 BSD-3-Clause 3항에 따라')
[void]$notice_text.AppendLine('저작권자와 기여자의 이름을 이 배포물의 홍보에 쓰지 않는다.')
[void]$notice_text.AppendLine()
[void]$notice_text.AppendLine('Skia 소스에는 이 저장소의 패치가 적용되어 있을 수 있다 (VERSION.json의 patches).')
[void]$notice_text.AppendLine()
[void]$notice_text.AppendLine('이 문서는 패키지에 든 모든 것의 고지다. 기능(SVG·텍스트·Skottie·AVIF)을 쓰지 않는 앱은')
[void]$notice_text.AppendLine('그 기능의 고지를 싣지 않아도 된다 — 기능마다 실행 파일에 들어오는 구성요소는')
[void]$notice_text.AppendLine('`NOTICE.json`의 `features`가, 아카이브마다 담긴 구성요소는 `libraries`가 적는다.')
if ($png_codec -eq 'rust') {
    [void]$notice_text.AppendLine('rust 갈래의 `png` crate에는 Skia의 captured-chunks.patch가 적용되어 있다.')
    [void]$notice_text.AppendLine(
        "Rust 표준 라이브러리(MIT OR Apache-2.0)의 고지는 ``$rust_document`` 에 있다.")
}
if ($is_android) {
    [void]$notice_text.AppendLine()
    [void]$notice_text.AppendLine('FreeType은 FTL과 GPLv2 중 하나를 고르는 이중 라이선스이고, 이 패키지는 FTL을 고른다.')
    [void]$notice_text.AppendLine('FTL은 이것을 쓰는 제품의 문서에 FreeType을 밝히라고 요구한다. 이 패키지로 앱을')
    [void]$notice_text.AppendLine('내는 쪽이 그 의무를 진다. FTL이 권하는 문구는 다음과 같다.')
    [void]$notice_text.AppendLine()
    [void]$notice_text.AppendLine('    Portions of this software are copyright © <year> The FreeType')
    [void]$notice_text.AppendLine('    Project (https://freetype.org).  All rights reserved.')
}

foreach ($entry in $notices) {
    [void]$notice_text.AppendLine()
    [void]$notice_text.AppendLine('----------------------------------------')
    [void]$notice_text.AppendLine("Component: $($entry.name)")
    [void]$notice_text.AppendLine('----------------------------------------')
    [void]$notice_text.AppendLine()
    [void]$notice_text.AppendLine((Get-Content -Raw -LiteralPath $entry.path))
}
$notice_path = Join-Path $package_root 'NOTICE.md'
Set-Content -LiteralPath $notice_path -Value $notice_text.ToString() -Encoding UTF8
Write-Output ('notices        : {0} components -> NOTICE.md' -f $notices.Count)

# NOTICE.json — 어느 아카이브와 어느 기능이 어느 고지를 요구하는가.
#
# 소비자가 기능을 옵션으로 뺄 때, 뺀 기능의 고지까지 앱에 싣지 않게 하려는 것이다.
# 두 갈래를 적는다.
#   libraries : 아카이브에 **담긴 것**이다. 멤버를 하나씩 걸어 GN 대상 이름(오브젝트 이름의
#               첫 마디, 예: harfbuzz.hb-shape.obj)으로 출처를 가른다. 손으로 적지 않는다.
#   features  : 그 기능을 쓸 때 실행 파일에 **들어오는 것**이다. third_party/features.json이
#               적고, scripts/probe_features.ps1이 링크 맵으로 확인한다. 둘이 다를 수 있다 —
#               Windows의 skia.lib는 expat을 담지만, expat은 SVG(XML 파서)를 쓸 때만 링크된다.
# rust 아카이브는 crate 전부와 Rust 표준 라이브러리, 그리고 함께 담긴 Skia 오브젝트다.
# mac에서는 Xcode의 ar(BSD)다. `ar t`가 멤버 이름을 내는 것은 같다.
$llvm_ar = if ($is_apple) {
    "$(& xcrun --find ar)".Trim()
}
elseif ($is_android) {
    Join-Path (Get-NdkPrebuilt) 'bin/llvm-ar'
}
else {
    Join-Path "$($toolchain_record.clang_win)" 'bin\llvm-ar.exe'
}
if (-not (Test-Path -LiteralPath $llvm_ar -PathType Leaf)) {
    throw "llvm-ar was not found next to the compiler that built this package: $llvm_ar"
}
$target_notices = @{
    'expat' = @('expat'); 'harfbuzz' = @('harfbuzz'); 'skunicode_icu' = @('skia', 'icu')
    'libjpeg' = @('libjpeg-turbo'); 'libjpeg12' = @('libjpeg-turbo'); 'libjpeg16' = @('libjpeg-turbo')
    'libwebp' = @('libwebp'); 'libwebp_sse41' = @('libwebp'); 'wuffs' = @('wuffs')
    'libavif' = @('libavif'); 'libgav1' = @('libgav1'); 'libyuv' = @('libyuv')
    'd3d12allocator' = @('d3d12allocator'); 'spirv_cross' = @('spirv-cross', 'spirv-headers')
    'freetype2' = @('freetype'); 'libpng' = @('libpng'); 'zlib' = @('zlib')
    'cpu-features' = @('cpu-features'); 'skcms' = @('skcms'); 'skcms_TransformHsw' = @('skcms')
    'skcms_TransformSkx' = @('skcms'); 'vulkanmemoryallocator' = @('vulkanmemoryallocator')
    'libgrapheme' = @('libgrapheme'); 'icu_bidi' = @('icu'); 'skunicode_libgrapheme' = @('skia')
}
$present_ids = @($notices | ForEach-Object { $_['id'] } | Where-Object { $_ } | Select-Object -Unique)
$library_notices = [ordered]@{}
foreach ($component in ($builds[0].required | Sort-Object)) {
    $ids = [System.Collections.Generic.SortedSet[string]]::new()
    if ($component -in $rust_png_components) {
        # libcxx_cc.a는 cxx crate의 C++ 쪽뿐이다. ffi 아카이브는 Skia 오브젝트도 함께 담는다.
        [void]$ids.Add('rust')
        if ($component -eq 'librust_png_ffi_rs.a') {
            [void]$ids.Add('skia')
        }
    }
    else {
        $member_archive = Join-Path $builds[0].directory $component
        foreach ($member in (& $llvm_ar t $member_archive)) {
            # BSD ar는 심볼 표도 멤버로 적는다 (__.SYMDEF SORTED).
            if ($member -like '__.SYMDEF*') { continue }
            $prefix = (($member -split '[/\\]')[-1] -split '\.')[0]
            # zlib·libwebp의 GN 대상은 갈래가 여럿이다 (zlib_adler32_simd 등).
            if ($prefix -like 'libwebp*') { $prefix = 'libwebp' }
            # Linux의 GN은 static_library의 오브젝트 이름에 lib를 붙인다 (libharfbuzz.VARC.o).
            # 이름 자체가 lib로 시작하는 대상(libjpeg·libwebp·libavif …)은 그대로다.
            if (-not $target_notices.ContainsKey($prefix) -and $prefix.StartsWith('lib')) {
                $prefix = $prefix.Substring(3)
            }
            if ($prefix -like 'zlib*') { $prefix = 'zlib' }
            $mapped = if ($target_notices.ContainsKey($prefix)) { $target_notices[$prefix] } else { @('skia') }
            foreach ($id in $mapped) { [void]$ids.Add($id) }
        }
    }
    $missing_ids = @($ids | Where-Object { $_ -ne 'rust' -and $_ -notin $present_ids })
    if ($missing_ids) {
        throw "$component carries $($missing_ids -join ', '), and NOTICE.md has no such notice."
    }
    $library_notices[$component] = @($ids)
}
$feature_records = [ordered]@{}
foreach ($feature in $feature_map.features.PSObject.Properties) {
    $value = $feature.Value
    $feature_records[$feature.Name] = [ordered]@{
        description      = $value.description
        requires         = @($value.requires)
        libraries        = @($value.libraries.$Target)
        system_libraries = @($value.system_libraries.$Target)
        notices          = @($value.notices.$Target)
    }
    foreach ($id in $value.notices.$Target) {
        if ($id -ne 'rust' -and $id -notin $present_ids) {
            throw "third_party/features.json gives $($feature.Name) the notice $id, and NOTICE.md has no such notice."
        }
    }
}
$notice_ids = [ordered]@{}
foreach ($id in ($present_ids + @('rust') | Select-Object -Unique)) {
    $sections = if ($id -eq 'rust') {
        @($notices | Where-Object { $_.name -like 'Rust crate:*' } | ForEach-Object { $_.name }) +
        @("Rust standard library ($rust_document)")
    }
    else {
        @($notices | Where-Object { $_['id'] -eq $id } | ForEach-Object { $_.name })
    }
    $notice_ids[$id] = $sections
}
$notice_map = [ordered]@{
    schema    = 1
    target    = $Target
    comment   = 'notices: the NOTICE.md sections ("Component: ...") of each id. libraries: what each archive contains. features: what an executable links in when it uses the feature (core is always in). An app ships the union of features.<used>.notices.'
    notices   = $notice_ids
    libraries = $library_notices
    features  = $feature_records
}
Set-Content -LiteralPath (Join-Path $package_root 'NOTICE.json') `
    -Value ($notice_map | ConvertTo-Json -Depth 8) -Encoding UTF8
Write-Output ('notice map     : {0} archives, {1} features -> NOTICE.json' -f $library_notices.Count,
    $feature_records.Count)

# ---------------------------------------------------------------------------
# 6. VERSION.json.
# ---------------------------------------------------------------------------
$skia_commit = ''
& git -C $skia_root rev-parse --is-inside-work-tree 2>&1 | Out-Null
if ($LASTEXITCODE -eq 0) {
    $skia_commit = (& git -C $skia_root rev-parse HEAD).Trim()
}
$milestone = ''
$milestone_file = Join-Path $skia_root 'include\core\SkMilestone.h'
if (Test-Path -LiteralPath $milestone_file -PathType Leaf) {
    if ((Get-Content -Raw -LiteralPath $milestone_file) -match 'SK_MILESTONE\s+(\d+)') {
        $milestone = $Matches[1]
    }
}
# build_skia.ps1이 거는 것과 같은 목록이다. 모듈 패치 다섯은 언제나, rust 패치는
# 대상마다 다른 것을 건다.
$patches = @('skia-160-separable-avif.patch', 'skia-160-skshaper-legacy-split.patch',
    'skia-160-runtime-icu-system.patch', 'skia-160-module-archives.patch',
    'skia-160-separable-libgrapheme.patch')
if ($is_ios) {
    $patches += 'skia-160-ios-arm64-only.patch'
}
if ($png_codec -eq 'rust') {
    $patches += if ($is_ios) {
        @('skia-160-bazel-rust-mac-toolchain.patch', 'skia-160-bazel-rust-ios.patch')
    }
    elseif ($is_mac) {
        @('skia-160-bazel-rust-mac-toolchain.patch')
    }
    elseif ($is_android) {
        @('skia-160-bazel-rust-android-ndk.patch',
            'skia-160-bazel-rust-android-triples.patch',
            'skia-160-bazel-rust-android-platform.patch') +
        # Mac에서 세웠으면 exec 도구를 링크하는 mac의 것도 걸렸다 (build_skia.ps1).
        @(if ((Get-NdkHost) -eq 'darwin-x86_64') { 'skia-160-bazel-rust-mac-toolchain.patch' })
    }
    else {
        @('skia-160-bazel-rust-windows-outputs.patch',
            'skia-160-bazel-rust-windows-debug-crt.patch')
    }
}

# 같은 Skia commit에서 나온 두 패키지를 가르는 것이 이것이다.
# commit만으로는 구별되지 않으므로 판번과 함께 적는다.
# win-x64의 키는 그대로 둔다 — luil의 fetch_skia.ps1이 이 파일을 읽는다.
$version_toolchain = if ($is_ios) {
    [ordered]@{
        compiler                     = $toolchain_record.compiler
        compiler_version             = $toolchain_record.compiler_version
        linker                       = $toolchain_record.linker
        xcode_version                = $toolchain_record.xcode_version
        ios_sdk                      = $toolchain_record.ios_sdk
        ios_deployment_target        = $toolchain_record.ios_deployment_target
        ios_simulator                = [bool]$toolchain_record.ios_simulator
        rust_bridge_compiler_version = $toolchain_record.rust_bridge_compiler_version
        is_trivial_abi               = $false
    }
}
elseif ($is_mac) {
    [ordered]@{
        compiler                     = $toolchain_record.compiler
        compiler_version             = $toolchain_record.compiler_version
        linker                       = $toolchain_record.linker
        xcode_version                = $toolchain_record.xcode_version
        macos_sdk                    = $toolchain_record.macos_sdk
        macos_deployment_target      = $toolchain_record.macos_deployment_target
        rust_bridge_compiler_version = $toolchain_record.rust_bridge_compiler_version
        is_trivial_abi               = $false
    }
}
elseif ($is_android) {
    [ordered]@{
        compiler                 = $toolchain_record.compiler
        compiler_version         = $toolchain_record.compiler_version
        linker                   = $toolchain_record.linker
        ndk_revision             = $toolchain_record.ndk_revision
        ndk_host                 = Get-NdkHost
        ndk_api                  = $toolchain_record.ndk_api
        rust_bridge_ndk_revision = $toolchain_record.rust_bridge_ndk_revision
        is_trivial_abi           = $false
    }
}
else {
    [ordered]@{
        compiler         = $toolchain_record.compiler
        compiler_version = $toolchain_record.compiler_version
        linker           = $toolchain_record.linker
        msvc_version     = $toolchain_record.msvc_version
        windows_sdk      = $toolchain_record.windows_sdk
        is_trivial_abi   = $false
    }
}

# 지금 시각이 아니라 빌드의 시각이다 (Get-PackageTimestamp). zip 항목의 시각도 같다.
$package_timestamp = Get-PackageTimestamp -toolchain_files @($builds | ForEach-Object { $_.toolchain })
$version = [ordered]@{
    schema                 = 2
    package_revision       = $package_revision
    packaged_at            = $package_timestamp.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    skia                   = [ordered]@{
        commit    = $skia_commit
        milestone = $milestone
        patches   = $patches
    }
    png_codec              = $png_codec
    toolchain              = $version_toolchain
    target                 = $Target
    include_vendor_headers = [bool]$IncludeVendorHeaders
    configurations         = $configuration_records
}
Set-Content -LiteralPath (Join-Path $package_root 'VERSION.json') `
    -Value ($version | ConvertTo-Json -Depth 8) -Encoding UTF8

# ---------------------------------------------------------------------------
# 7. 생산자 기계의 경로가 실리지 않았는지 본다.
# ---------------------------------------------------------------------------
# 공개 자산이다. 사용자 이름이 든 경로가 하나라도 남으면 압축하지 않고 멈춘다.
# toolchain.json·args.gn·아카이브에서 걷어 낸 것이 다른 자리로 새지 않았는지를
# 마지막에 한 번에 확인하는 자리다.
#
# 찾는 것은 홈 디렉터리, Bazel의 출력 자리 이름(_bazel_<사용자>), 그리고 저장소와
# Skia 트리의 경로다 — 저장소가 사용자 이름의 폴더 아래에 있으면 홈이 아니어도
# 이름이 실린다. 구분자는 양쪽을 다 보고, **대소문자는 가리지 않는다.** Windows의
# 경로는 대소문자를 가리지 않고, Bazel은 그것을 소문자로 적는다 — 처음의 검사가
# 대소문자를 가려 Windows Debug의 c:\users\<사용자>를 놓쳤다 (2026-10-02).
$producer_markers = [System.Collections.Generic.List[string]]::new()
$user_name = if ($env:OS -eq 'Windows_NT') { $env:USERNAME } else { $env:USER }
$marker_paths = @($repository_root, $skia_root)
$marker_paths += if ($env:OS -eq 'Windows_NT') { $env:USERPROFILE } else { $HOME }
foreach ($path in ($marker_paths | Where-Object { $_ })) {
    $producer_markers.Add($path)
    $producer_markers.Add(($path -replace '\\', '/'))
    $producer_markers.Add(($path -replace '/', '\'))
}
if ($user_name) {
    $producer_markers.Add("_bazel_$user_name")
}
$leaks = [System.Collections.Generic.List[string]]::new()
if ($producer_markers.Count -gt 0) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;

public static class SkiaPackageScan {
    static byte Lower(byte b) { return (b >= (byte)'A' && b <= (byte)'Z') ? (byte)(b + 32) : b; }

    // pattern은 소문자로 넘긴다. ASCII 영문자만 대소문자를 가리지 않고 맞춘다.
    public static bool Contains(string path, byte[] pattern) {
        using (FileStream file = File.OpenRead(path)) {
            byte[] buffer = new byte[1 << 20];
            int carry = pattern.Length - 1;
            int offset = 0;
            int read;
            while ((read = file.Read(buffer, offset, buffer.Length - offset)) > 0) {
                int total = offset + read;
                for (int i = 0; i + pattern.Length <= total; i++) {
                    if (Lower(buffer[i]) != pattern[0]) { continue; }
                    int j = 1;
                    while (j < pattern.Length && Lower(buffer[i + j]) == pattern[j]) { j++; }
                    if (j == pattern.Length) { return true; }
                }
                if (total >= carry) {
                    Array.Copy(buffer, total - carry, buffer, 0, carry);
                    offset = carry;
                } else {
                    offset = total;
                }
            }
        }
        return false;
    }
}
'@
    $patterns = @($producer_markers | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique |
            ForEach-Object { , [System.Text.Encoding]::UTF8.GetBytes($_) })
    foreach ($file in Get-ChildItem -LiteralPath $package_root -Recurse -File) {
        foreach ($pattern in $patterns) {
            if ([SkiaPackageScan]::Contains($file.FullName, $pattern)) {
                $leaks.Add($file.FullName.Substring($package_root.Length + 1))
                break
            }
        }
    }
}
if ($leaks.Count -gt 0) {
    throw @"
The package carries a path from this machine ($($producer_markers -join ', ')):
  $($leaks -join "`n  ")
It would publish the producer's user name. Find where it comes from before packaging.
"@
}
Write-Output ('producer paths : none ({0} markers checked, case-insensitive)' -f
    @($producer_markers | ForEach-Object { $_.ToLowerInvariant() } | Select-Object -Unique).Count)

# ---------------------------------------------------------------------------
# 8. 압축 (선택).
# ---------------------------------------------------------------------------
$package_size = (Get-ChildItem -LiteralPath $package_root -Recurse -File | Measure-Object -Property Length -Sum).Sum
Write-Output ''
Write-Output ('Package: {0} ({1:N1} MB)' -f $package_root, ($package_size / 1MB))

if ($Archive) {
    $suffix = if ($skia_commit) { $skia_commit.Substring(0, 12) } else { 'unknown' }
    $flavour = ($configurations | ForEach-Object { $_.ToLowerInvariant() }) -join '-'
    # png 갈래는 이름에 넣지 **않는다** — 발행하는 것은 rust 코덱 갈래 하나뿐이고
    # (luil의 LUIL_SKIA_REQUIRED_ARGUMENTS가 그것을 요구한다), 소비자에게
    # 고를 것이 없는 값을 파일 이름에 담아 봐야 "Rust로 빌드한 Skia"로 오해될 뿐이다.
    #
    # libpng 갈래는 물러설 자리로만 남아 있다. 그쪽으로 만들면 이름이 갈려야 한다 —
    # 같은 Skia commit에서 서로 링크 호환되지 않는 두 패키지가 나오기 때문이다.
    #
    # 판번은 **넣는다.** 같은 commit을 다시 세운 것이 서로 다른 물건일 수 있고
    # (도구사슬이 바뀌면 그렇다), 소비자의 skia-prep.json이 파일 이름으로 고정하기
    # 때문이다. r1은 번호를 붙이기 전에 발행한 MSVC 패키지라 이름에 번호가 없다.
    # 판번은 대상마다 따로 세므로 대상과 짝으로 읽는다 (r2-win-x64, r1-android-arm64).
    $codec_part = if ($png_codec -eq 'rust') { '' } else { "-$png_codec" }
    $archive_name = 'skia-prep-{0}-r{1}-{2}{3}-{4}{5}.zip' -f `
        $suffix, $package_revision, $Target, $codec_part, $flavour, $ArchiveSuffix
    $archive_path = Join-Path (Split-Path -Parent $package_root) $archive_name
    if (Test-Path -LiteralPath $archive_path) {
        Remove-Item -LiteralPath $archive_path -Force
    }
    Write-PackageZip -source $package_root -destination $archive_path -timestamp $package_timestamp
    $archive_size = (Get-Item -LiteralPath $archive_path).Length
    Write-Output ('Archive: {0} ({1:N1} MB)' -f $archive_path, ($archive_size / 1MB))
    Write-Output ('SHA-256: {0}' -f (Get-FileHashText -path $archive_path))
}
