#!/bin/bash
# Xcode Cloud 每次編譯都會先跑這支（抓完程式之後、解析套件之前）。GitHub Actions 不會跑它。
#
# repo 裡的 MiSay.xcodeproj 只是讓 Xcode Cloud 認得專案與 scheme，裡面的檔案清單不會跟著每次改動更新。
# 所以這裡照 project.xcode-cloud.yml 重新產一份，版本號與 build 號也在這裡帶進去
# （Xcode Cloud 不能像 ios-release.yml 那樣從 xcodebuild 命令列帶）。
set -euo pipefail

# 跟 .github/workflows/ 兩個檔釘同一版；要升版三個地方一起改（安全標準八：版本與內容一起釘死）。
XCODEGEN_VERSION="2.46.0"
XCODEGEN_SHA256="4d9e34b62172d645eed6457cac13fc222569974098ef4ee9c3368bedf0196806"

PROJECT="MiSay.xcodeproj"
RESOLVED="${PROJECT}/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
GENERATED_SPEC=".xcode-cloud.generated.yml"

# 這支放在 ios-native/ci_scripts/，專案在上一層
cd "$(dirname "$0")/.."

# 版本號：推 tag（v0.3.9）就用 tag；其餘用 ios-release.yml 的 BRANCH_MARKETING_VERSION，
# 兩條出版路線讀同一個數字，升版只要改一個地方。
if [[ "${CI_TAG:-}" == v* ]]; then
  MARKETING_VERSION="${CI_TAG#v}"
else
  MARKETING_VERSION="$(sed -nE 's/^[[:space:]]*BRANCH_MARKETING_VERSION:[[:space:]]*"([^"]*)".*$/\1/p' \
    ../.github/workflows/ios-release.yml | head -1)"
fi
if ! [[ "${MARKETING_VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: 版本號讀不到或格式不對：「${MARKETING_VERSION}」" >&2
  exit 1
fi

# build 號用 Xcode Cloud 的流水號。App 與小工具擴充要同一個值，App Store 才收。
BUILD_NUMBER="${CI_BUILD_NUMBER:-1}"
if ! [[ "${BUILD_NUMBER}" =~ ^[0-9]+$ ]]; then
  echo "error: build 號不是數字：「${BUILD_NUMBER}」" >&2
  exit 1
fi
echo "版本 ${MARKETING_VERSION}，build ${BUILD_NUMBER}"

TOOLS="$(mktemp -d)"
trap 'rm -rf "${TOOLS}" "${GENERATED_SPEC}"' EXIT

curl -fsSL -o "${TOOLS}/xcodegen.zip" \
  "https://github.com/yonaskolb/XcodeGen/releases/download/${XCODEGEN_VERSION}/xcodegen.zip"
echo "${XCODEGEN_SHA256}  ${TOOLS}/xcodegen.zip" | shasum -a 256 -c -
unzip -q "${TOOLS}/xcodegen.zip" -d "${TOOLS}"
test -x "${TOOLS}/xcodegen/bin/xcodegen"

# Xcode Cloud 不准編譯時自己解析套件版本，一定要用 repo 裡這份；重產專案前先留一份，沒了就放回去。
if [ ! -f "${RESOLVED}" ]; then
  echo "error: repo 裡沒有 ${RESOLVED}" >&2
  exit 1
fi
cp "${RESOLVED}" "${TOOLS}/Package.resolved"

cat > "${GENERATED_SPEC}" <<EOF
include:
  - project.xcode-cloud.yml
settings:
  base:
    MARKETING_VERSION: "${MARKETING_VERSION}"
    CURRENT_PROJECT_VERSION: "${BUILD_NUMBER}"
EOF

"${TOOLS}/xcodegen/bin/xcodegen" generate --spec "${GENERATED_SPEC}"
test -d "${PROJECT}"

if [ ! -f "${RESOLVED}" ]; then
  mkdir -p "$(dirname "${RESOLVED}")"
  cp "${TOOLS}/Package.resolved" "${RESOLVED}"
fi

# 跟 ios-native-ci.yml 同一條：Privacy Manifest 要真的在 App 的資源裡，送審才看得到。
grep -q "PrivacyInfo.xcprivacy in Resources" "${PROJECT}/project.pbxproj"
# 帶進去的版本號真的寫進專案了才算數
grep -q "MARKETING_VERSION = ${MARKETING_VERSION};" "${PROJECT}/project.pbxproj"
