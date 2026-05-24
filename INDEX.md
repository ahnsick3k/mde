# mde - Markdown Editor

macOS용 마크다운 에디터 (SwiftUI + AppKit)

- **플랫폼:** macOS 13.0+
- **Swift:** 5.9
- **빌드:** XcodeGen (`project.yml`) → Xcode
- **번들ID:** com.ahnsick.mde

---

## 파일 구조

```
mde/
├── CLAUDE.md                # AI 코딩 가이드라인
├── project.yml              # XcodeGen 프로젝트 설정
├── mde_icon.png             # 앱 아이콘 원본 이미지
├── mde.xcodeproj/           # Xcode 프로젝트 (xcodegen generate로 생성)
│
└── mde/                     # 소스 코드 루트
    ├── mdeApp.swift         # @main 엔트리포인트, WindowGroup, Commands 정의
    ├── ContentView.swift    # NavigationSplitView (Sidebar + Detail 레이아웃)
    │
    ├── Models/              # 데이터 모델 & 상태 관리
    │   ├── AppState.swift   # ObservableObject - 전역 앱 상태 관리
    │   ├── FileItem.swift   # 파일 트리 모델 (사이드바용)
    │   └── Theme.swift      # 테마 설정 및 저장
    │
    ├── Views/               # UI 뷰 컴포넌트
    │   ├── SidebarView.swift      # 멀티 워크스페이스 아코디언 사이드바
    │   ├── LiveEditorView.swift   # 에디터 뷰 (Edit/Code 모드 전환)
    │   ├── WYSIWYGEditor.swift    # WYSIWYG 라이브 편집기 구현
    │   └── SettingsView.swift     # 설정 화면
    │
    ├── Services/            # 비즈니스 로직 서비스 (현재 비어있음)
    │
    ├── Resources/           # 리소스 파일
    │   └── Info.plist       # 앱 메타데이터
    │
    └── Assets.xcassets/     # 에셋 카탈로그
        ├── Contents.json
        └── AppIcon.appiconset/  # 앱 아이콘 세트
```

---

## 주요 기능

| 기능 | 설명 |
|------|------|
| Edit 모드 | 라이브 WYSIWYG - 커서 위치만 마크다운 문법 표시 |
| Code 모드 | 원시 텍스트, 모노스페이스 |
| 플로팅 메뉴 | 빈 줄에서 + 버튼으로 삽입 메뉴 |
| 멀티 워크스페이스 | 아코디언 UI로 여러 폴더 관리 |
| 탭 편집 | 멀티 문서 동시 편집 |
| 드래그 앤 드롭 | 파일 이동 지원 |
| 정렬 | 이름/생성일/크기 기준 |

---

## 빌드 방법

```bash
cd "/Users/ahnsick/Library/Mobile Documents/com~apple~CloudDocs/mde"
xcodegen generate
xcodebuild -scheme mde -destination 'platform=macOS' build
```
