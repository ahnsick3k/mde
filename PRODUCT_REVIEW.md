# mde — Product Design Review

> **Reviewer:** Senior Product Designer (Apple App Ecosystem)
> **Date:** 2026-05-30
> **Version:** Current main branch
> **Platform:** macOS 13.0+ (SwiftUI + AppKit)

---

## Executive Summary

mde는 Typora 스타일의 WYSIWYG 마크다운 에디터로, macOS 네이티브 앱으로서의 기본기는 갖추고 있다. 멀티 워크스페이스, 탭 기반 편집, 커스텀 단축키, 테마 프리셋 등 핵심 기능은 구현되어 있으나, **사용자 경험의 깊이와 디테일** 측면에서 경쟁 앱(Typora, Obsidian, Bear, iA Writer, Ulysses)과의 격차가 존재한다.

---

## 1. 사용자로서 느끼는 불편한 점 (Pain Points)

### 1.1 파일/문서 관리

| 문제 | 설명 | 심각도 |
|------|------|--------|
| **검색 기능 부재** | 파일 검색(⌘⇧F)이 없음. 문서가 많아지면 사이드바 스크롤만으로 찾기 불가능 | 🔴 Critical |
| **문서 내 검색/치환 없음** | Find & Replace(⌘F)가 구현되어 있지 않음 | 🔴 Critical |
| **최근 파일 기능 없음** | 앱 재실행 시 마지막 작업 컨텍스트가 사라짐 (restoreTabsOnLaunch 옵션은 있으나 실제 구현 불확실) | 🟠 High |
| **새 파일 이름 자동 생성** | `Untitled-2026-May-30-19-09-39.md` 형식이 비직관적. 사용자가 바로 이름을 지정하게 해야 함 | 🟡 Medium |
| **폴더 생성 불가** | 사이드바에서 새 폴더를 만들 수 없음 | 🟡 Medium |
| **드래그 앤 드롭 피드백** | 파일 이동 시 시각적 드롭 타겟 인디케이터 미흡 | 🟡 Medium |

### 1.2 에디터 경험

| 문제 | 설명 | 심각도 |
|------|------|--------|
| **이미지 삽입이 로컬 경로 절대값** | `![image](/Users/...path)` 형태로 삽입되어 이식성 없음. 상대 경로 또는 에셋 복사 필요 | 🔴 Critical |
| **플로팅 메뉴가 Code 모드에서만 작동** | Edit(WYSIWYG) 모드에서 가장 필요한 기능인데 오히려 사용 불가 | 🟠 High |
| **Split View (편집 + 프리뷰) 없음** | Code 모드에서 실시간 프리뷰를 옆에 볼 수 없음 | 🟠 High |
| **Undo/Redo 상태 표시 없음** | 사용자가 현재 변경 히스토리를 인지할 수 없음 | 🟡 Medium |
| **자동완성/스니펫 없음** | 마크다운 문법 자동완성(예: `[` 입력 시 `]()` 자동) 미지원 | 🟡 Medium |
| **Word/Character count 없음** | 글쓰기 도구의 기본 기능인 글자수/단어수 표시가 없음 | 🟡 Medium |
| **Focus mode 없음** | 현재 문단 외 흐리게 처리하는 집중 모드 미지원 | 🟢 Low |

### 1.3 저장 & 동기화

| 문제 | 설명 | 심각도 |
|------|------|--------|
| **Auto-save 불안정** | debounce 300ms + DispatchQueue.main.asyncAfter 0.1초 조합이 WKWebView↔Swift 간 동기화 누락 가능성 | 🟠 High |
| **저장 실패 시 사용자 피드백 없음** | `try?`로 에러를 무시하고 있어, 디스크 풀 등 상황에서 데이터 유실 가능 | 🔴 Critical |
| **버전 히스토리/스냅샷 없음** | 실수로 내용 삭제 시 복구 불가 | 🟡 Medium |
| **iCloud 충돌 해결 UI 없음** | iCloud Drive에 저장하는 구조인데 충돌 시 대응 없음 | 🟡 Medium |

### 1.4 UI/UX 디테일

| 문제 | 설명 | 심각도 |
|------|------|--------|
| **설정 화면이 별도 AppState 인스턴스** | `SettingsView`에서 `@StateObject private var appState = AppState()` → 메인 앱 상태와 동기화 안 됨! | 🔴 Critical (버그) |
| **다크/라이트 전환이 툴바에만** | 시스템 설정 연동은 되지만 System 모드로 되돌리는 UI가 toolbar에 없음 (2-state toggle) | 🟡 Medium |
| **빈 상태(Empty State) 디자인 빈약** | "Select a file to start editing"만 표시. 최근 파일, 퀵 액션 등 없음 | 🟡 Medium |
| **탭 바 오버플로우 처리 없음** | 탭이 많아지면 수평 스크롤에만 의존, 축소/드롭다운 없음 | 🟡 Medium |
| **접근성(Accessibility) 미고려** | VoiceOver 라벨, Dynamic Type 대응 부족 | 🟡 Medium |

---

## 2. 추가되어야 할 기능 (Feature Gaps)

### 🔴 P0 — 즉시 필요

1. **전체 검색 (Global Search)** — ⌘⇧F로 모든 워크스페이스 파일 내 텍스트 검색
2. **문서 내 Find & Replace** — ⌘F / ⌘⌥F
3. **저장 실패 핸들링** — 에러 얼럿 + 임시 백업
4. **설정 화면 버그 수정** — SettingsView가 독립 AppState를 생성하는 치명적 버그

### 🟠 P1 — 핵심 경쟁력

5. **Export 기능** — PDF, HTML, DOCX 내보내기
6. **이미지 관리** — 상대 경로 지원, 드래그 앤 드롭 이미지 삽입, 에셋 폴더 자동 복사
7. **Split View** — Code + Preview 분할 보기
8. **Outline/TOC 패널** — 헤딩 기반 문서 구조 네비게이션
9. **Quick Open (⌘P)** — 파일명으로 빠르게 열기 (VS Code 스타일)
10. **태그/메타데이터 시스템** — YAML front-matter 지원

### 🟡 P2 — 차별화

11. **Focus Mode** — 현재 문단 하이라이트, 나머지 dim
12. **Typewriter Mode** — 커서 항상 화면 중앙
13. **Custom CSS 지원** — 프리뷰/에디터에 사용자 CSS 적용
14. **마크다운 확장** — Mermaid 다이어그램, LaTeX 수식, 각주
15. **Backlinks / Wiki-style 링크** — `[[파일명]]` 으로 문서 간 연결
16. **Command Palette (⌘⇧P)** — 모든 액션을 검색으로 실행
17. **플러그인/익스텐션 시스템** — 커뮤니티 확장
18. **iOS/iPadOS 동반 앱** — Universal app으로 확장

---

## 3. 경쟁 앱 비교 분석

| 기능 | mde | Typora | Obsidian | Bear | iA Writer | Ulysses |
|------|-----|--------|----------|------|-----------|---------|
| WYSIWYG 편집 | ✅ | ✅ | ❌ | ✅ | ❌ | ✅ |
| 코드 모드 | ✅ | ✅ | ✅ | ❌ | ✅ | ❌ |
| 멀티 워크스페이스 | ✅ | ❌ | ✅ (Vault) | ❌ | ❌ | ✅ |
| 전체 검색 | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Find & Replace | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Export (PDF/HTML) | ❌ | ✅ | ✅ | ✅ | ✅ | ✅ |
| 이미지 관리 | ⚠️ 절대경로 | ✅ | ✅ | ✅ | ✅ | ✅ |
| Backlinks | ❌ | ❌ | ✅ | ✅ | ❌ | ❌ |
| Split View | ❌ | ❌ | ✅ | ❌ | ✅ | ❌ |
| Outline/TOC | ❌ | ✅ | ✅ | ✅ | ❌ | ✅ |
| Focus Mode | ❌ | ✅ | ❌ | ❌ | ✅ | ✅ |
| iOS 지원 | ❌ | ❌ | ✅ | ✅ | ✅ | ✅ |
| 무료 | ✅ | ❌($15) | ✅ (Core) | ❌(구독) | ❌($50) | ❌(구독) |
| 커스텀 테마 | ✅ | ✅ | ✅ | ❌ | ❌ | ❌ |
| 커스텀 단축키 | ✅ | ❌ | ✅ | ❌ | ❌ | ❌ |
| 네이티브 macOS | ✅ | ✅ | ❌(Electron) | ✅ | ✅ | ✅ |
| 성능 (대용량) | ⚠️ WKWebView | ✅ | ⚠️ | ✅ | ✅ | ✅ |

### mde의 고유 강점

- **진정한 네이티브 macOS** + WYSIWYG: Obsidian(Electron)과 차별화
- **커스텀 단축키 + 테마**: iA Writer/Bear보다 유연
- **무료 + 로컬 파일 기반**: 구독 모델 거부감 있는 유저에게 어필
- **멀티 워크스페이스**: Typora에 없는 기능

### mde의 핵심 약점

- **검색/치환 부재**: 에디터의 가장 기본적인 기능 누락
- **Export 불가**: 마크다운의 핵심 가치(범용 포맷 변환)를 활용하지 못함
- **WKWebView 의존**: 대용량 문서에서 성능 이슈 우려, TextKit 2 기반이 이상적

---

## 4. 아키텍처 & 코드 품질 소견

### 긍정적
- CLAUDE.md를 통한 명확한 개발 가이드라인 수립
- AppState 중앙 상태 관리 패턴 일관성
- XcodeGen 사용으로 프로젝트 파일 충돌 방지
- NotificationCenter 기반 커맨드 라우팅 (멀티 윈도우 대응)

### 개선 필요
- **SettingsView 치명적 버그**: `@StateObject private var appState = AppState()` → 메인 앱 상태와 완전히 분리된 새 인스턴스. 설정 변경이 실제 앱에 반영 안 됨
- **NotificationCenter 과도 사용**: 타입 안전성 부족, Combine Publisher 또는 Environment Action으로 대체 고려
- **WKWebView WYSIWYG**: JS↔Swift 브릿지가 복잡하고 디버깅 어려움. 장기적으로 TextKit 2 기반 네이티브 렌더러 검토
- **에러 핸들링 부재**: `try?` 남용으로 실패 시 무음 처리

---

## 5. 디자인 방향 제안

### 단기 (1-2주)
```
1. SettingsView 버그 수정 (앱 상태 공유)
2. ⌘F Find & Replace 구현
3. 저장 실패 시 사용자 알림
4. 이미지 상대 경로 전환
```

### 중기 (1-2개월)
```
5. Global Search (⌘⇧F)
6. Quick Open (⌘P)
7. PDF/HTML Export
8. Outline 사이드 패널
9. Split View (Code + Preview)
10. 빈 상태 개선 (최근 파일, 퀵 액션)
```

### 장기 (3-6개월)
```
11. TextKit 2 기반 네이티브 에디터 (WKWebView 탈피)
12. iOS/iPadOS 앱
13. Mermaid/LaTeX 지원
14. Backlinks & Graph View
15. Plugin 시스템
```

---

## 6. 한 줄 요약

> **mde는 "macOS 네이티브 + WYSIWYG + 무료"라는 명확한 포지셔닝을 갖고 있으나, 검색·내보내기·에러 핸들링 등 에디터의 기본기를 먼저 채워야 경쟁 앱 사용자를 끌어올 수 있다.**

---

*이 리뷰는 코드 분석과 경쟁 앱 비교를 바탕으로 작성되었으며, 실제 빌드/실행 환경에서의 사용성 테스트는 포함하지 않았습니다.*
