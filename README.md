<h1 align="center">
  <a href="https://github.com/leeminjae017/tinycast"><img src="docs/images/icon.png" alt="Tinycast app icon" width="128" height="128"></a><br>
  Tinycast
</h1>

<p align="center">
  생산성을 위한 네이티브 macOS 런처. 빠르고, 가볍고, 오픈소스입니다.<br>
  <sub><a href="https://github.com/abue-ammar/tinycast">abue-ammar/tinycast</a>의 한국어·기능 개선 포크입니다.</sub>
</p>

<p align="center">
  <a href="https://tinycast.dev"><strong>공식 웹사이트</strong></a> ·
  <a href="#설치"><strong>설치</strong></a> ·
  <a href="#이-포크의-추가-기능"><strong>포크 변경점</strong></a> ·
  <a href="https://tinycast.dev/docs/"><strong>문서</strong></a>
</p>

<p align="center">
  <a href="https://github.com/leeminjae017/tinycast/actions/workflows/build-fork.yml"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/github/ci/leeminjae017/tinycast.svg?variant=ghost&amp;font=geist-mono&amp;mode=dark&amp;workflow=build-fork.yml&amp;label=FORK%20BUILD&amp;logo=lu:Hammer&amp;valueColor=4ADE80" /><img alt="Fork build status" src="https://shieldcn.dev/github/ci/leeminjae017/tinycast.svg?variant=ghost&amp;font=geist-mono&amp;mode=light&amp;workflow=build-fork.yml&amp;label=FORK%20BUILD&amp;logo=lu:Hammer&amp;valueColor=16A34A" /></picture></a>
  <picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/MACOS-26%2B.svg?variant=ghost&amp;font=geist-mono&amp;mode=dark&amp;logo=apple" /><img alt="macOS 26 이상" src="https://shieldcn.dev/badge/MACOS-26%2B.svg?variant=ghost&amp;font=geist-mono&amp;mode=light&amp;logo=apple" /></picture>
  <picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/SWIFT-6.svg?variant=ghost&amp;font=geist-mono&amp;mode=dark&amp;logo=swift&amp;valueColor=FB923C" /><img alt="Swift 6" src="https://shieldcn.dev/badge/SWIFT-6.svg?variant=ghost&amp;font=geist-mono&amp;mode=light&amp;logo=swift&amp;valueColor=EA580C" /></picture>
  <a href="LICENSE"><picture><source media="(prefers-color-scheme: dark)" srcset="https://shieldcn.dev/badge/LICENSE-AGPL--3.0.svg?variant=ghost&amp;font=geist-mono&amp;mode=dark&amp;logo=lu:Scale" /><img alt="License: AGPL-3.0" src="https://shieldcn.dev/badge/LICENSE-AGPL--3.0.svg?variant=ghost&amp;font=geist-mono&amp;mode=light&amp;logo=lu:Scale" /></picture></a>
</p>

<p align="center">
  <img src="docs/images/screenshot-applications.png" alt="Tinycast 응용 프로그램 그리드 화면" width="760">
</p>

<p align="center">
  <img src="docs/images/screenshot-currency.png" alt="Tinycast 한국어 환율 변환 화면" width="760">
</p>

SwiftUI와 AppKit으로 만든 네이티브 앱입니다. 외부 런타임 의존성, Electron, 텔레메트리가 없으며 Raycast 확장 프로그램도 실행할 수 있습니다.

[원본 프로젝트 모든 기능 보기 →](https://tinycast.dev/#features)

## 이 포크의 추가 기능

- **한국어 현지화 개선**: 자연스러운 한국어 UI 번역 적용
- **응용 프로그램 그리드 화면**: 7열 Launchpad 스타일 그리드, 드래그 정렬, 2×2 폴더 및 5×3 페이지 분할(휠·트랙패드·하단 dot 드래그 전환), 검색 시 폴더 내 앱 바로 펼침
- **한글 환율 표시 및 입력**: `100달러`, `50유로`, `200엔`, `399리라` 등 전 세계 통화 한글 입력 및 한국어 통화명(`미국 달러`, `대한민국 원`) 표시
- **실시간 주식 시세 카드**: 미국 티커(`aapl`, `amzn`, `mu`, `sndk` 등 대소문자 무관) 및 국내 종목(`삼성전자`, `삼전`, `하이닉스`, `네이버` 등) 실시간 조회
- **한글 초성·자모·영타 오타 검색**: `ㅋㄹㄷ` → `캘린더`, `apah` → `메모` 등 한국어 친화 검색 지원

## 설치

### 이 포크 버전 (Apple Silicon, macOS 26 이상)

[GitHub Actions (`Build Fork Release`)](https://github.com/leeminjae017/tinycast/actions/workflows/build-fork.yml)의 최신 성공 빌드에서 `Tinycast-arm64` 아티팩트를 다운로드한 뒤 압축을 풀고 `Tinycast.app`을 `/Applications`로 옮겨 실행하세요.

```sh
xattr -dr com.apple.quarantine /Applications/Tinycast.app
```

### 원본 Tinycast 설치

```sh
brew install --cask tinycast
brew install --cask tinycast@beta
```

- **DMG:** 공증 완료된 원본 빌드는 [원본 Releases](https://github.com/abue-ammar/tinycast/releases)에서 다운로드할 수 있습니다.
- **Intel Mac:** [Homebrew tap](https://github.com/abue-ammar/homebrew-tinycast)에서 설치할 수 있습니다.

## 후원

Tinycast는 무료이며 앞으로도 무료입니다. 원본 프로젝트 개발을 후원하려면 [tinycast.dev/support](https://tinycast.dev/support)를 방문해 주세요.

## 라이선스

Tinycast는 [AGPL-3.0 라이선스](LICENSE)를 따릅니다.
