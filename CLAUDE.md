# CLAUDE.md

프로젝트별 지침. LLM 코딩 실수를 줄이기 위한 행동 가이드라인.

## 프로젝트 개요

- **앱 이름:** mde (Markdown Editor)
- **플랫폼:** macOS 13.0+ (SwiftUI + AppKit)
- **Swift:** 5.9
- **빌드:** XcodeGen (`project.yml`) → `xcodegen generate` → Xcode 빌드
- **번들ID:** com.ahnsick.mde

## 아키텍처

- `mdeApp.swift`: 진입점과 메뉴 명령, `ContentView.swift`: 레이아웃과 명령 연결
- `Models/AppState.swift`: 공유 상태 및 파일·탭·검색·저장 관리
- `Models/FileItem.swift`, `InlineMarkdown.swift`, `Theme.swift`: 파일 트리, 인라인 마크다운, 테마
- `Views/LiveEditorView.swift`, `WYSIWYGEditor.swift`: Edit, Code, Split 편집기
- `Views/QuickOpenView.swift`, `SearchPanelView.swift`, `FindReplaceView.swift`: 빠른 열기와 검색/치환
- `Views/OutlineView.swift`, `ExportService.swift`: 헤딩 탐색과 PDF/HTML 내보내기
- `Views/SidebarView.swift`, `SettingsView.swift`, `StatusBarView.swift`: 탐색과 설정 및 상태 표시

외부 변경 감지와 Review는 개발 중이다.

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

- **Edit 모드:** Live Preview (Obsidian식). 활성 줄도 서식 즉시 적용 + 마커(#, **, -, > 등)만 옅게 표시, 비활성 줄은 마커 숨김(font size 0.1 + color clear) + decoration(불릿/체크박스/인용선). 한글 IME 조합 중 재스타일 금지. 리스트/인용 Enter 연속(빈 항목 Enter 시 종료), 비활성 체크박스 클릭 토글, 표는 모노스페이스 + Tab 셀 이동(마지막 셀 Tab 시 새 행), 이미지는 인라인이면 alt만 링크 스타일·경로는 옅게, 단독 줄 로컬 파일이면 NSTextAttachment 없이 줄 높이 예약 + 레이아웃 매니저 그리기로 렌더(최대 높이 320pt, 활성 줄은 문법 표시+높이 유지, 원격 URL은 문법 표시 유지). 순수 로직은 `Models/LivePreviewLogic.swift`
- **Code 모드:** 원시 텍스트 편집
- **Split 모드:** 코드 편집과 렌더링 미리보기
- **탐색:** Quick Open (⌘P), 워크스페이스 검색 (⌘⇧F), 문서 검색/치환 (⌘F / ⌘⌥F), Outline
- **기타:** PDF/HTML Export, Focus Mode (⌘⇧M)
- **플로팅 삽입 메뉴:** 빈 줄에서 + 버튼 → 확장 시 X로 전환

### 파일 관리

- 멀티 워크스페이스 폴더 (아코디언 UI)
- 드래그 앤 드롭 파일 이동
- 정렬: 이름/생성일/크기
- 탭 기반 멀티 문서 편집

## 빌드 & 테스트

```bash
./scripts/build.sh
./scripts/test.sh
```

서명과 공증 절차는 [README.md](README.md)를 참고한다.

## 성공 기준

이 가이드라인이 작동하면: diff에 불필요한 변경 없음, 과잉 설계로 인한 재작성 없음, 구현 전에 명확한 질문이 옴.

<!-- CI rerun trigger: runner capacity cancellation, 2026-12-29 -->
