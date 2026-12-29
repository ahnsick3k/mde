# mde 코드 및 문서 안내

macOS 13.0+용 Markdown 에디터. Swift 5.9, SwiftUI와 AppKit을 사용하며 `project.yml`에서 XcodeGen으로 프로젝트를 생성한다. 번들 ID는 `com.ahnsick.mde`다.

## 주요 파일

| 경로 | 역할 |
|---|---|
| `mde/mdeApp.swift` | 앱 진입점과 메뉴 명령 |
| `mde/ContentView.swift` | 사이드바·에디터 레이아웃과 명령 연결 |
| `mde/Models/AppState.swift` | 문서, 탭, 워크스페이스, 검색 및 저장 상태 |
| `mde/Models/FileItem.swift`, `InlineMarkdown.swift`, `Theme.swift` | 파일 트리, 인라인 마크다운, 테마 |
| `mde/Views/LiveEditorView.swift`, `WYSIWYGEditor.swift` | Edit, Code, Split 편집 및 미리보기 |
| `mde/Views/QuickOpenView.swift`, `SearchPanelView.swift`, `FindReplaceView.swift` | 빠른 파일 열기, 워크스페이스 검색, 문서 검색/치환 |
| `mde/Views/OutlineView.swift`, `ExportService.swift` | 헤딩 탐색, PDF/HTML 내보내기 |
| `mde/Views/SidebarView.swift`, `SettingsView.swift`, `StatusBarView.swift` | 파일 탐색, 설정, 상태 표시 |
| `scripts/build.sh`, `scripts/test.sh`, `scripts/notarize.sh` | 빌드, 테스트, 서명 및 공증 |
| `PRODUCT_REVIEW.md`, `docs/USAGE_LOG.md` | 현재 제품 검토, 7일 사용 기록 템플릿 |

Quick Open은 ⌘P, 전체 검색은 ⌘⇧F, 문서 검색/치환은 ⌘F / ⌘⌥F다. Focus Mode는 ⌘⇧M으로 전환한다. 외부 변경 감지와 Review는 개발 중이다.

빌드와 공증에 필요한 도구 및 환경변수는 [README.md](README.md)를 참고한다.
