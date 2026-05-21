# CLAUDE.md

프로젝트별 지침. LLM 코딩 실수를 줄이기 위한 행동 가이드라인.

## 프로젝트 개요

- **앱 이름:** mde (Markdown Editor)
- **플랫폼:** macOS 13.0+ (SwiftUI + AppKit)
- **Swift:** 5.9
- **빌드:** XcodeGen (`project.yml`) → `xcodegen generate` → Xcode 빌드
- **번들ID:** com.ahnsick.mde

## 아키텍처

```
mde/
├── mdeApp.swift          # @main, WindowGroup, Commands
├── ContentView.swift     # NavigationSplitView (Sidebar + Detail)
├── Models/
│   ├── AppState.swift    # ObservableObject (전역 상태)
│   ├── FileItem.swift    # 파일 트리 모델
│   └── Theme.swift       # 테마 설정 + 저장
├── Views/
│   ├── SidebarView.swift     # 멀티 워크스페이스 아코디언 사이드바
│   ├── LiveEditorView.swift  # 에디터 (Edit/Code 모드 + 플로팅 메뉴)
│   └── SettingsView.swift    # 설정 화면
└── Resources/
    └── Info.plist
```

## 핵심 규칙

### 1. 생각 먼저, 코드 나중

- 가정을 명시적으로 밝혀라. 불확실하면 물어봐라.
- 여러 해석이 있으면 제시하라 — 임의로 선택하지 마라.
- 더 간단한 접근법이 있으면 말하라.

### 2. 단순성 우선

- 요청한 것 이상의 기능 없음.
- 한 번만 쓰이는 코드에 추상화 없음.
- 요청하지 않은 "유연성" 없음.
- 200줄이 50줄로 가능하면 다시 써라.

### 3. 수술적 변경

- 관련 없는 코드를 "개선"하지 마라.
- 기존 스타일에 맞춰라.
- 변경으로 발생한 고아 코드(unused import 등)만 정리하라.
- 기존 dead code는 언급만 하고 삭제하지 마라.

### 4. 목표 지향 실행

- 작업을 검증 가능한 목표로 변환하라.
- 멀티 스텝 작업은 간단한 플랜을 먼저 제시하라.

## 코딩 컨벤션

### SwiftUI / AppKit

- `@Published` 변경은 뷰 업데이트 도중 금지 → `DispatchQueue.main.async` 사용
- NSViewRepresentable에서 Coordinator 패턴 준수
- 상태는 `AppState` (ObservableObject) 중앙 관리
- 뷰는 가능한 작게, 컴포넌트 분리

### 네이밍

- 파일명: PascalCase (`LiveEditorView.swift`)
- 타입: PascalCase (`struct FileItem`)
- 프로퍼티/함수: camelCase (`func selectFile()`)
- enum case: camelCase (`case dateCreated`)

### 마크다운 에디터 핵심 동작

- **Edit 모드:** 라이브 WYSIWYG. 커서가 있는 줄만 서식 문법 표시, 나머지는 숨김 (font size 0.1 + color clear)
- **Code 모드:** 원시 텍스트, 모노스페이스, 서식 없음
- **플로팅 삽입 메뉴:** 빈 줄에서 + 버튼 → 확장 시 X로 전환

### 파일 관리

- 멀티 워크스페이스 폴더 (아코디언 UI)
- 드래그 앤 드롭 파일 이동
- 정렬: 이름/생성일/크기
- 탭 기반 멀티 문서 편집

## 빌드 & 테스트

```bash
cd /Users/lt-025/Library/Mobile\ Documents/com~apple~CloudDocs/mde
xcodegen generate
open mde.xcodeproj
# Xcode에서 빌드 (Cmd+B) 또는:
# xcodebuild -scheme mde -destination 'platform=macOS' build
```

## 성공 기준

이 가이드라인이 작동하면: diff에 불필요한 변경 없음, 과잉 설계로 인한 재작성 없음, 구현 전에 명확한 질문이 옴.
