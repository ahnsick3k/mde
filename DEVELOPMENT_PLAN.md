# mde 고도화 병렬 실행 계획

**기준 커밋** `main@72be850` · **실행 환경** Codex Terra high · **승인 범위** H1~H5 전체 + Git HEAD 읽기 전용 비교

| 항목 | 계획 |
|---|---|
| 전체 작업 | **33개** |
| 실행 웨이브 | **11개 (W0~W10)** |
| 최대 병렬 세션 | **6개** |
| 수정·신규 파일 | 81개 경로 |
| 동일 웨이브 파일 충돌 | **0건 검증** |
| 최우선 출시 조건 | 조용한 덮어쓰기 0건, 저장 실패 후 유실 0건 |
| 검증 | GitHub Actions macOS CI + 순수 로직 XCTest |
| 공증 | 스크립트·문서·CI 준비 및 모의 실행까지 |

**바로 시작할 세션은 T0, P0, F0, N0, D0 다섯 개다.** 동시 실행 슬롯이 세 개라면 T0, P0, F0부터 시작한다.

기획안과 실제 레포를 대조해 배정했다. 신규 파일명과 일부 세부 정책은 구현을 위한 제안이다. 현재 읽기 전용 환경에서 별도 Markdown 파일 생성 승인 요청이 실패해 전체 계획을 아래에 제공한다.

---

## 1. 코드 확인 결과

### 병렬화에 영향을 주는 실제 구조

| 파일 | 확인한 내용 | 계획에 반영한 사항 |
|---|---|---|
| `Models/AppState.swift:18–40` | `OpenTab`이 content, isEdited, encoding을 직접 보유 | 기존 UUID를 유지하면서 문서 세션으로 점진 이전 |
| `AppState.swift:286–298` | `currentContent`의 변경을 300ms debounce 후 dirty 처리 | 빠른 탭 전환과 저장 직전 입력 누락 회귀 테스트 필수 |
| `AppState.swift:325–419` | 백업, 단일 탭 저장, 활성 탭 저장, 전체 저장 구현 | 저장 엔진 추출 후 진입점 통합 |
| `AppState.swift:822–914` | 탭 닫기에서 직접 쓰기 호출. Edit flush는 1초 뒤 현재 내용을 fallback으로 사용 | 닫기 우회 경로 제거, 비동기 응답에 문서 식별자 부여 |
| `ContentView.swift:182–194` | 창 닫기에서 전체 탭 저장 | 충돌 시 창 닫기 차단 |
| `mdeApp.swift:267–275,397–401` | 앱 종료와 창 닫기가 별도 저장 경로 보유 | 종료 취소, 중복 저장 방지 검증 |
| `Views/LiveEditorView.swift:140–204` | Edit는 WYSIWYGEditor, Code·Split은 RawCodeEditor 사용 | 실제 사용 중인 두 편집기에만 세션 연결 |
| `Views/WYSIWYGEditor.swift:293–369` | 전역 flush 알림 수신과 텍스트 변경 후 스타일 재적용 | 세션별 flush 제한과 한글 조합 보호 |
| `Views/LiveEditorView.swift:1411–1714` | Preview는 Swift로 HTML 생성 | 기존 구현에서 공통 본문 변환기 추출 |
| `Views/ExportService.swift:68–131,257–435` | Export는 JavaScript 파서 사용. PDF도 동일 경로 사용 | 본문 변환 공유, PDF 렌더링 유지 |
| `Views/OutlineView.swift:97–145` | 별도 헤딩 파서 보유 | Review와 섹션 인덱스 공유 |
| `Views/SidebarView.swift:109–119` | Outline 파서를 다시 호출해 개수 계산 | 구조 해석 중복 제거 |
| `project.yml` | `mde/`, `mdeTests/` 디렉터리 전체를 소스로 수집 | 신규 Swift 파일마다 프로젝트 설정 수정 불필요 |
| `.github/workflows/ci.yml` | macos-15에서 XcodeGen 재생성 후 무서명 테스트 | 기존 CI 확장 |
| `mdeTests/` | 테스트 메서드 22개, Zoom·FileItem·InlineMarkdown 중심 | H1 착수 전 회귀 테스트 추가 |

### 특히 주의할 구멍

현재 저장 안전성을 확보하려면 `saveCurrentFile()`만 고쳐서는 부족하다.

```text
⌘S ─────────────── saveCurrentFile
탭 전환 ─────────── prepareForDocumentTransition
탭 닫기 ─────────── performCloseTab → 직접 쓰기
비활성 탭 저장 ───── saveTab
창 닫기 ─────────── saveAllEditedTabs
앱 종료 ─────────── saveAllEditedTabs
                         │
                         ▼
             DocumentSaveService
                         │
             원본 재검증 및 복구본 보존
                         │
                  안전한 파일 교체
```

모든 원본 쓰기 경로가 같은 충돌 판정과 복구 정책을 거쳐야 한다.

---

## 2. 실행 원칙

### 세션 운영

- 작업 ID 하나당 Codex Terra high 세션 하나.
- 같은 웨이브의 세션은 직전 통합 커밋에서 각각 브랜치와 worktree를 분리한다.
- 담당 파일만 수정한다. 같은 파일의 다른 함수도 병렬 수정하지 않는다.
- 각 세션은 신규 API, 변경 파일, 테스트 이름, 미검증 사항을 인계한다.
- 통합 담당자가 웨이브 단위로 병합하고 CI를 확인한다.
- 공용 파일의 추가 변경이 필요하면 기존 담당 작업에 배정한다.
- 기존 SwiftUI·AppKit·Coordinator 패턴과 영어 UI 스타일을 유지한다.

### 검증 환경

이 Linux VM에는 `xcodebuild`뿐 아니라 `swift` 실행 파일도 없다.

따라서 순수 로직은 Foundation 중심으로 분리하고 XCTest를 작성하되 실제 실행은 기존 macOS CI에서 진행한다. 별도 Swift 패키지나 테스트용 로직 사본은 만들지 않는다.

현재 CI는 `main` 대상 PR과 `main` push에서 동작하므로 통합 브랜치의 초안 PR을 이용하는 방식을 권장한다.

### 파일 표기

아래 작업표에서 Swift 파일 확장자는 생략한다.

| 약어 | 실제 경로 |
|---|---|
| `A/` | `mde/` |
| `M/` | `mde/Models/` |
| `V/` | `mde/Views/` |
| `S/` | `mde/Services/` 신규 |
| `T/` | `mdeTests/` |

### 검증 표기

- **U** — 순수 로직 단위 테스트
- **M** — GitHub Actions macOS 통합 테스트
- **L** — Linux 정적 확인 및 셸 검증
- **H** — 실제 macOS 수동 QA

---

## 3. 전체 웨이브

| 웨이브 | 병렬 실행 작업 | 세션 수 | 통합 완료 기준 |
|---|---|---:|---|
| W0 | T0 · P0 · F0 · N0 · D0 | 5 | 변경 전 회귀 기준선 확보 |
| W1 | S1 · I1 · F1 · G1 | 4 | 세션·구조·HTML·Git 로직 확보 |
| W2 | S2 · M2 · K2 · B2 · D2 · F2 | 6 | 독립 서비스와 탭별 상태 구현 |
| W3 | E3 · P3 · R3 · I3 | 4 | 편집기 동기화·저장 엔진·검토 로직 검증 |
| W4 | S4 · C4 · R4 | 3 | 저장 경로 단일화 |
| W5 | M5 · V5 · P5 | 3 | 외부 감시·충돌 처리 연결 |
| W6 | U6 · B6 | 2 | 무손실 UI·검토 기준 통합 |
| W7 | U7 · T7 | 2 | 읽기 전용 Review와 H1 회귀 통과 |
| W8 | U8 | 1 | 부분 복원·Undo·검토 완료 |
| W9 | Q9 · D9 | 2 | 최종 교차 회귀와 문서 |
| W10 | X10 | 1 | 프로젝트 동기화 및 최종 CI |
| **합계** | | **33** | |

```mermaid
flowchart TD
    W0["W0 · 회귀 기준선 / 공증 준비 / 문서"]
    W1["W1 · DocumentSession / 구조 / HTML / Git"]
    W2["W2 · 탭 상태 / 감시 / 이력 / 기준 / diff / Export"]
    W3["W3 · 편집기 동기화 / 저장 엔진 / Review 상태 / Outline"]
    W4["W4 · 저장 통합 / 충돌 화면 / 검토 계산"]
    W5["W5 · 외부 변경 연결 / 검토 화면 / 성능"]
    W6["W6 · 충돌 UI / 검토 기준 연결"]
    W7["W7 · 읽기 전용 Review / 무손실 회귀"]
    W8["W8 · Resolve / Undo"]
    W9["W9 · 최종 회귀 / 문서"]
    W10["W10 · XcodeGen / 최종 CI"]

    W0 --> W1 --> W2 --> W3 --> W4 --> W5 --> W6 --> W7 --> W8 --> W9 --> W10
```

---

# 4. 작업별 상세 배정표

## W0 — 회귀 기준선과 독립 준비

**5개 세션 병렬. 선행 작업 없음.**

### T0 — H5 저장·탭·인코딩 회귀 테스트

| 항목 | 내용 |
|---|---|
| 담당 파일 | `M/AppState`, `T/DocumentIOTests`, `T/TabTransitionTests`, `T/TestDocumentEnvironment` |
| 의존성 | 없음 |
| 병렬 그룹 | W0 |
| 구현 | 테스트용 임시 폴더, 독립 UserDefaults, 오류 수집기 주입. 기존 저장 동작을 호출하는 테스트 추가 |
| 완료 조건 | 기존 저장·탭 동작 재현 가능. 사용자 실제 데이터 접근 없음 |
| 검증 | M |

필수 테스트

- UTF-8, BOM 포함 UTF-16, CRLF 저장·재열기
- 기존 `.mde-backup` 생성
- 활성·비활성 탭 편집 상태
- 자동저장 on/off 전환
- 탭 닫기 취소
- 탭 복원
- 저장 실패 후 dirty 유지

현재 결함은 재현 절차로 남기고 해당 수정 작업에서 통과 테스트로 전환한다.

### P0 — H5 CI와 성능 기준선

| 항목 | 내용 |
|---|---|
| 담당 파일 | `.github/workflows/ci.yml`, `scripts/qa_performance.swift`, `T/EditorBaselineTests` |
| 의존성 | 없음 |
| 병렬 그룹 | W0 |
| 구현 | 기존 CI에 성능 측정과 xcresult·로그·생성 프로젝트 artifact 보관 추가 |
| 완료 조건 | 변경 전 수치와 실제 XCTest 결과를 이후 웨이브에서 비교 가능 |
| 검증 | M |

기존 `qa_performance.swift`는 앱과 별도로 저장·파싱 로직을 복제하고 있다. 실제 입력 성능은 별도 XCTest로 측정한다.

### F0 — H4 공통 마크다운 fixture

| 항목 | 내용 |
|---|---|
| 담당 파일 | `T/MarkdownFixtures`, `T/MarkdownContractTests`, `V/LiveEditorView`, `V/ExportService` |
| 의존성 | 없음 |
| 병렬 그룹 | W0 |
| 구현 | 기존 Preview·Export 본문을 테스트할 최소 접근점 추가. 공통 입력과 기대 결과 정의 |
| 완료 조건 | 경로별 현재 차이가 재현되고 목표 문법 동작이 고정됨 |
| 검증 | U, M |

표본은 제목 1~6, 목록, 체크박스, 인용, 표, 코드 펜스, `<br>`, 링크, 상대 이미지, 이스케이프, 한글을 포함한다.

### N0 — H3 서명·공증 준비

| 항목 | 내용 |
|---|---|
| 담당 파일 | `scripts/notarize.sh`, `.github/workflows/notarization.yml`, `docs/NOTARIZATION.md` |
| 의존성 | 없음 |
| 병렬 그룹 | W0 |
| 구현 | Developer ID 서명, hardened runtime, timestamp, ZIP 제출, 결과 확인, staple, 검증, 재압축 절차 준비 |
| 완료 조건 | 인증서 없는 환경에서 dry-run 성공. 인증정보 누락·거절·실패 시 안전하게 중단 |
| 검증 | L, M |

- 기존 무서명 CI 유지
- 별도 수동 워크플로 구성
- 비밀정보 출력 금지
- 실제 인증서 가져오기, 공증 제출, 릴리스 업로드 제외
- 모의 공증 성공을 실제 공증 성공으로 표시하지 않음

### D0 — H5 현황 문서와 실사용 기록

| 항목 | 내용 |
|---|---|
| 담당 파일 | `INDEX.md`, `PRODUCT_REVIEW.md`, `docs/REVIEW-TRIAL.md` |
| 의존성 | 없음 |
| 병렬 그룹 | W0 |
| 구현 | 낡은 기능 평가 수정. 현재 구현과 향후 구현 분리. 7일 실사용 기록 양식 추가 |
| 완료 조건 | 검색·치환·Split·최근 파일·이미지·저장 오류 처리 등의 현재 구현과 문서 일치 |
| 검증 | L, H |

---

## W1 — 공통 로직과 인터페이스

**4개 세션 병렬.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **S1** | H1 문서 세션과 디스크 스냅샷 | `M/DocumentSession`<br>`M/DocumentSnapshot`<br>`S/DocumentFileIO`<br>`T/DocumentSessionTests`<br>`T/DocumentSnapshotTests` | T0, P0 | Base·Local·Disk·Reviewed 분리. 문서 ID, 세대, revision, 원본 바이트 지문 정의. clean/dirty/충돌/삭제/읽기 실패 상태 전이 검사. **U/M** |
| **I1** | H2·H4 섹션 및 블록 인덱스 | `M/MarkdownStructure`<br>`T/MarkdownStructureTests` | F0 | 문단·목록 항목·코드 줄·표의 원문 범위 생성. 중복 제목, 펜스 내부 #, CRLF, 한글·이모지 UTF-16 범위 왕복 검사. **U** |
| **F1** | H4 Preview HTML 본문 추출 | `M/MarkdownHTMLRenderer`<br>`M/InlineMarkdown`<br>`V/LiveEditorView`<br>`T/MarkdownHTMLRendererTests` | F0, P0 | 기존 Swift HTML 변환기를 추출하고 Preview 연결. 테마·줌·baseURL·렌더 취소 유지. 공통 fixture 통과. **U/M** |
| **G1** | Git HEAD 읽기 전용 공급자 | `S/GitHeadProvider`<br>`T/GitHeadProviderTests` | 없음 | 로컬 HEAD 커밋 ID와 문서 blob 반환. 한글·공백·하위 폴더·미추적·저장소 밖·첫 커밋 전·Git 부재 검사. HEAD·index·작업 파일 불변. **M** |

### S1에서 확정할 핵심 계약

| 상태 | 의미 |
|---|---|
| Base | 마지막으로 동기화한 원본과 바이트 지문 |
| Local | 현재 편집 버퍼와 편집 revision |
| Disk | 최근 관찰한 실제 파일 또는 삭제·읽기 실패 상태 |
| Reviewed | 마지막 검토 완료 시점의 독립 스냅샷 |

이 네 상태는 서로 다른 수명주기를 가진다. 일반 저장 성공이 Reviewed를 변경하지 않도록 한다.

---

## W2 — 독립 서비스 구현

**6개 세션 병렬. 최대 병렬화 구간.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **S2** | H1 탭별 세션 연결 | `M/AppState`<br>`M/DocumentSession`<br>`T/SessionRoutingTests` | S1 | OpenTab UUID 유지. 편집 상태를 세션에 귀속. 즉시 dirty 갱신. A 입력 직후 B 전환, 동일 내용 두 탭, 비활성 갱신, 닫힌 탭의 늦은 이벤트 검사. **M** |
| **M2** | H1 외부 파일 감시기 | `S/DocumentMonitor`<br>`T/DocumentMonitorTests` | S1 | DispatchSource 파일·부모 디렉터리 관찰. 원자 교체 후 재연결. 연속 쓰기, 삭제·재생성, rename, 감시 종료 후 콜백 검사. **M** |
| **K2** | H1 복구 이력 저장소 | `S/RecoveryStore`<br>`M/RecoveryPolicy`<br>`T/RecoveryStoreTests` | S1, T0 | 앱 전용 저장소. 문서별 최근 20개·7일·용량 제한·끄기·중복 제거. 손상·공간 부족·이동·한글 복원 검사. **U/M** |
| **B2** | H2 검토 기준 저장소 | `S/ReviewBaselineStore`<br>`M/ComparisonSource`<br>`T/ReviewBaselineTests` | S1, G1 | 마지막 검토, 직전 열기, 사용자 스냅샷, HEAD, 다른 파일의 출처 모델링. 재실행·이동·기준 저장 실패·복구 정리 후 기준 보존 검사. **U/M** |
| **D2** | H2 문단 diff와 토큰 강조 | `M/ParagraphDiff`<br>`M/ReviewChange`<br>`T/ParagraphDiffTests` | I1 | 삽입·수정·삭제 및 양쪽 범위 계산. 삭제 원위치 보존. 숫자·부정어·URL·체크 변경, 반복 문단, 전체 역적용 원문 일치 검사. **U** |
| **F2** | H4 Export HTML·PDF 연결 | `V/ExportService`<br>`A/ContentView`<br>`T/MarkdownContractTests`<br>`T/ExportRenderingTests` | F1 | 중복 JS 파서 제거. 동일 Swift 본문을 HTML·PDF에 공급. 상대 이미지, 테마, PDF 생성 검사. 공통 fixture 본문 불일치 0건. **U/M** |

### D2의 diff 단위

| 콘텐츠 | 변경 단위 |
|---|---|
| 일반 텍스트 | 문단 |
| 제목 | 섹션 제목 |
| 목록 | 개별 항목 |
| 체크리스트 | 개별 항목과 체크 상태 |
| 코드 펜스 | 내부 줄 |
| 표 | 전체 블록 |
| 삭제 문단 | 원래 위치의 접힌 항목 |

토큰 강조 표본에는 다음 변경을 반드시 포함한다.

- `7일 → 30일`
- `15% → 25%`
- `필수 → 선택`
- `포함한다 → 포함하지 않는다`
- 링크 텍스트는 동일하고 URL만 변경
- 체크박스 상태만 변경

---

## W3 — 편집기 동기화와 핵심 안전 로직

**4개 세션 병렬.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **E3** | H1 편집기 동기화·한글 입력 보호 | `M/AppState`<br>`V/LiveEditorView`<br>`V/WYSIWYGEditor`<br>`A/ContentView`<br>`T/EditorSyncTests` | S2, F2 | flush를 문서·편집기별로 제한. 조합 중 외부 반영·재스타일·닫기 보류. 다른 탭·창 응답, timeout, 빠른 전환, 검색·치환 검사. **M/H** |
| **P3** | H1 안전 저장 엔진 | `S/DocumentSaveService`<br>`S/DocumentFileIO`<br>`T/DocumentSaveServiceTests` | S1, K2 | 저장 직전 원본 재검증, 임시 파일 쓰기, 교체 전 실제 버전 보존과 결과 확인. 동일 mtime·크기 변경, 저장 중 재수정, 디스크 오류 검사. **U/M** |
| **R3** | H2 Review 상태와 복원 계산 | `M/ReviewSession`<br>`M/ReviewPatch`<br>`T/ReviewSessionTests`<br>`T/ReviewPatchTests` | B2, D2 | 확인·보류·편집·복원·검토 완료 분리. revision과 예상 원문 검증. 삭제 복원, 중복 문단, 오래된 범위, 보류 후 재진입 검사. **U** |
| **I3** | H4 Outline 구조 공유 | `V/OutlineView`<br>`V/SidebarView`<br>`T/OutlineIndexTests` | I1 | Outline과 Sidebar가 공통 섹션 인덱스 사용. 제목 클릭 위치, 줄 번호, UTF-16 오프셋 유지. **U/M** |

### P3의 저장 판정

| 조건 | 처리 |
|---|---|
| `Local == Base`, 외부 변경 | 안정된 Disk를 자동 반영 |
| `Disk == Base`, 로컬 편집 | 정상 저장 진행 |
| `Local == Disk` | 중복 충돌 없이 동기화 |
| Local과 Disk가 각자 변경 | 원본 저장 중단, 충돌 상태 생성 |
| 원본 삭제 | 자동 재생성 금지, 사용자에게 알림 |
| 원본 읽기 실패 | 저장 보류 |
| 이전 버전 보존 실패 | 파괴적 교체 중단 |
| 저장 중 Local 추가 편집 | 새 편집의 dirty 유지 |

비협조적인 외부 프로세스가 최종 검사와 교체 사이에 다시 쓸 수 있으므로, 실제 교체되는 이전 버전까지 보존하고 대조하는 방향으로 설계한다.

---

## W4 — 저장 경로 통합과 화면 준비

**3개 세션 병렬.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **S4** | H1 모든 원본 저장 경로 단일화 | `M/AppState`<br>`A/mdeApp`<br>`A/ContentView`<br>`T/SaveRouteTests`<br>`T/DocumentIOTests` | E3, P3 | ⌘S·탭 전환·활성/비활성 탭 닫기·전체 저장·창 닫기·종료가 모두 저장 엔진 사용. 실패·충돌 시 닫기와 종료 취소. **M** |
| **C4** | H1 충돌·복구 독립 화면 | `V/ConflictView`<br>`V/RecoveryHistoryView`<br>`T/ConflictChoiceTests` | P3, K2 | 비교·사본 저장·디스크 사용·명시 덮어쓰기·취소 및 이력 미리보기 구성. 화면은 콜백으로 동작. 새 Disk 도착 시 기존 확인 무효화. **U/M** |
| **R4** | H2 검토 계산 및 기준 선택 | `S/ReviewController`<br>`T/ReviewControllerTests` | R3, G1, B2 | 비교 출처 선택, 비동기 diff 취소, 변경 집계, 진행 상태 관리. 느린 Git 응답·문서 전환·외부 재변경 검사. **U/M** |

**W4 통과 조건**

`AppState.swift`에 남아 있는 원본 직접 쓰기 우회 경로가 없어야 한다. 배포 공증, PDF Export, 사용자 사본은 각각 독립된 작업으로 관리한다.

---

## W5 — 외부 변경과 상태 연결

**3개 세션 병렬.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **M5** | H1 감시·이력·충돌 처리 통합 | `M/AppState`<br>`S/ExternalChangeCoordinator`<br>`T/ExternalChangeTests` | S4, M2, K2, B2 | 열기·복원·닫기·이동·이름 변경에 감시 연결. clean 자동 반영, dirty 충돌, 자체 저장 억제, 감시 누락, 비활성 탭 처리 검사. **M** |
| **V5** | H2 Overview·Inspect 화면 | `V/ReviewPanel`<br>`V/ReviewInspector`<br>`T/ReviewPresentationTests` | R4, I3 | 기준·변경 수·필터·섹션 분포·이전/현재·토큰 강조·삭제 펼치기. 키보드 이동과 VoiceOver 표시 제공. **U/M/H** |
| **P5** | H5 성능 회귀 측정 | `T/ReviewPerformanceTests`<br>`T/SavePerformanceTests` | S4, R4, I3, F2, P0 | 실제 저장 엔진·인덱스·diff·HTML 반복 측정. 1·5·20 MB, 반복 문단 최악 입력, 취소 처리 검사. **M** |

M5가 끝날 때 W6에서 사용할 외부 변경 상태, 충돌 조치, 이력 설정, 세션별 검토 접근 API를 확정한다.

---

## W6 — 충돌 UI와 검토 기준 통합

**2개 세션 병렬.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **U6** | H1 충돌 UI·복구 이력·설정 | `V/LiveEditorView`<br>`V/SettingsView`<br>`V/ConflictView`<br>`V/RecoveryHistoryView`<br>`T/ConflictFlowTests` | M5, C4 | 일반 외부 변경 비모달 알림, 비활성 탭 표시, 충돌 조치와 복구 목록 연결. 이력 비활성화·용량 설정 제공. **M/H** |
| **B6** | H2 문서별 검토 상태 연결 | `M/AppState`<br>`S/ReviewController`<br>`T/ReviewLifecycleTests` | M5, R4 | 문서별 검토 기준과 진행 상태 유지. 닫기·재열기·재실행·기준 지정·HEAD 비교 연결. 저장으로 Reviewed가 변경되지 않음. **M** |

### 충돌 UI의 행동 계약

| 행동 | 실제 결과 |
|---|---|
| 비교 | Local과 Disk를 읽기 전용으로 표시 |
| 사본 저장 | 다른 URL에 Local 저장. 원본 충돌 유지 |
| 디스크 버전 사용 | Local을 복구 가능하게 보존한 뒤 Disk 적용 |
| 덮어쓰기 | 현재 Disk 재확인 및 이전본 보존 후 명시적으로 저장 |
| 취소 | 두 버전과 충돌 상태 유지 |

---

## W7 — 읽기 전용 Review와 무손실 검증

**2개 세션 병렬. v1.1 기능 경계.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **U7** | H2 Review 화면 통합 | `V/LiveEditorView`<br>`V/WYSIWYGEditor`<br>`V/OutlineView`<br>`V/SidebarView`<br>`A/ContentView`<br>`V/ReviewPanel`<br>`T/ReviewNavigationTests` | U6, B6, V5 | 기존 세 모드 위에 Review 상태 연결. Outline 개수·여백 마커·선택 이동·기준 선택·HEAD 비교 연결. 세 모드 유지 검사. **M/H** |
| **T7** | H1·H5 무손실 통합 회귀 | `T/SafeEditingMatrixTests`<br>`T/FileRaceTests` | U6, B6 | 실제 파일 교체와 결정론적 이벤트 순서를 모두 검증. 원본 바이트·세션 ID·dirty·복구본을 단언. **M** |

**T7에서 H1 안전성 테스트가 실패하면 W8의 복원 기능 연결보다 해당 결함 수정을 우선한다.**

---

## W8 — Resolve와 Undo

**1개 세션 단독 실행.**

### U8 — H2 확인·복원·직접 편집·보류·검토 완료

| 항목 | 내용 |
|---|---|
| 담당 파일 | `V/LiveEditorView`, `V/WYSIWYGEditor`, `V/ReviewPanel`, `M/AppState`, `S/ReviewController`, `T/ReviewActionTests` |
| 의존성 | U7, T7, R3 |
| 병렬 그룹 | W8 단독 |
| 검증 | M, H |

구현 계약

| 행동 | 버퍼 | 원본 파일 | 검토 상태 |
|---|---|---|---|
| 확인 | 유지 | 유지 | 확인 완료 |
| 이전 내용 복원 | 변경, Undo 가능 | 유지 | diff 재계산 |
| 직접 편집 | 해당 범위 편집 | 유지 | diff 재계산 |
| 보류 | 유지 | 유지 | 미검토 유지 |
| 검토 완료 | 유지 | 유지 | Reviewed 갱신 |

완료 조건

- 부분 복원 한 번에 Undo 한 번으로 되돌릴 수 있다.
- Redo가 정상 작동한다.
- 삭제된 문단을 원래 위치에 복원한다.
- 검토 도중 문서가 변경되면 오래된 복원 요청을 차단한다.
- 한글 조합 중에는 복원을 보류한다.
- 미검토·보류·충돌이 남아 있으면 검토 완료를 차단하는 정책을 적용한다.
- 검토 기준 기록 실패 시 기존 기준을 유지한다.

---

## W9 — 최종 회귀와 문서 확정

**2개 세션 병렬. v1.2 기능 경계.**

| ID | 작업 | 담당 파일 | 의존성 | 완료 조건·테스트 |
|---|---|---|---|---|
| **Q9** | H2·H5 최종 교차 회귀 | `T/ReviewIntegrationTests`<br>`T/EditorRegressionTests` | U8, P5 | 외부 교체→검토→복원→Undo→재수정→안전 저장→재열기 시나리오. 세 모드 검색·치환·스타일·이미지·HEAD 비교 회귀. **M/H** |
| **D9** | H5 최종 제품·개발 문서 | `README.md`<br>`INDEX.md`<br>`PRODUCT_REVIEW.md`<br>`docs/REVIEW-TRIAL.md` | D0, U8, N0, F2, P5 | 실제 구현, 파일 지도, 복구 위치, 기준 선택, Git 제한, 공증 상태와 알려진 한계를 문서화. **L/H** |

---

## W10 — 최종 통합

### X10 — 프로젝트 동기화 및 최종 CI

| 항목 | 내용 |
|---|---|
| 담당 파일 | `mde.xcodeproj/project.pbxproj` |
| | `mde.xcodeproj/xcshareddata/xcschemes/mde.xcscheme` |
| | `mde.xcodeproj/project.xcworkspace/contents.xcworkspacedata` |
| 의존성 | Q9, D9 |
| 병렬 그룹 | W10 단독 |
| 검증 | M |

현재 레포는 Xcode 프로젝트 생성물을 Git으로 추적하고 있다. 모든 신규 파일이 병합된 뒤 macOS CI의 XcodeGen 생성물을 회수하여 필요한 변경만 반영한다.

완료 조건

- 신규 Swift 파일과 테스트가 빌드 대상에 포함됨
- 재생성 결과에 의도하지 않은 차이 없음
- 최종 커밋 기준 전체 XCTest 통과
- 성능 측정 결과와 xcresult 확보
- 공증 모의 실행 결과 확인
- 실제 공증 및 릴리스 업로드 미실행

---

# 5. 파일 충돌 지도

둘 이상의 작업이 수정하는 파일 전체다. 각 행의 왼쪽 작업이 끝난 뒤 다음 작업이 소유권을 인수한다.

| 파일 | 순차 소유권 |
|---|---|
| **`M/AppState`** | T0 → S2 → E3 → S4 → M5 → B6 → U8 |
| **`V/LiveEditorView`** | F0 → F1 → E3 → U6 → U7 → U8 |
| **`A/ContentView`** | F2 → E3 → S4 → U7 |
| `V/WYSIWYGEditor` | E3 → U7 → U8 |
| `S/ReviewController` | R4 → B6 → U8 |
| `V/ReviewPanel` | V5 → U7 → U8 |
| `M/DocumentSession` | S1 → S2 |
| `S/DocumentFileIO` | S1 → P3 |
| `V/ExportService` | F0 → F2 |
| `V/OutlineView` | I3 → U7 |
| `V/SidebarView` | I3 → U7 |
| `V/ConflictView` | C4 → U6 |
| `V/RecoveryHistoryView` | C4 → U6 |
| `T/DocumentIOTests` | T0 → S4 |
| `T/MarkdownContractTests` | F0 → F2 |
| `INDEX.md` | D0 → D9 |
| `PRODUCT_REVIEW.md` | D0 → D9 |
| `docs/REVIEW-TRIAL.md` | D0 → D9 |

### 가장 중요한 병목

```text
AppState.swift

T0 ──── S2 ── E3 ── S4 ── M5 ── B6 ──── U8
W0      W2    W3    W4    W5    W6      W8


LiveEditorView.swift

F0 ── F1 ──── E3 ──────────── U6 ── U7 ── U8
W0    W1      W3              W6    W7    W8
```

이 두 파일의 담당 순서를 지키는 것이 전체 병렬 실행의 핵심이다.

### 단독 소유 파일

| 파일 | 담당 |
|---|---|
| `.github/workflows/ci.yml` | P0 |
| `.github/workflows/notarization.yml` | N0 |
| `scripts/notarize.sh` | N0 |
| `scripts/qa_performance.swift` | P0 |
| `mde.xcodeproj/` 추적 생성물 | X10 |
| `project.yml` | 변경 예정 없음 |

신규 테스트도 각 작업별로 파일을 분리한다. 여러 세션이 하나의 `AppStateTests.swift` 같은 공용 테스트 파일에 코드를 추가하는 방식은 피한다.

**검증 결과:** 33개 작업의 담당 경로 81개를 대조했으며, 동일 웨이브 내 중복 수정 0건, 선행 의존성 역전 0건이다.

---

# 6. 공통 설계 결정

## 6.1 문서 생명주기

```text
문서 열기
    │
    ├─ Base 생성
    ├─ Local 초기화
    ├─ Disk 관찰 시작
    └─ Reviewed 조회
          │
          ▼
      문서 편집
          │
    외부 변경 감지
          │
    ┌─────┴─────┐
    │           │
  clean       dirty
    │           │
 자동 반영    충돌 상태
    │           │
    └─────┬─────┘
          │
      사용자 판단
```

- 실행 중 식별자는 탭 UUID를 유지한다.
- 파일 이동·이름 변경에는 새로운 경로 세대를 부여한다.
- 비동기 응답은 문서 ID와 revision을 대조한다.
- 감시 이벤트는 메인 스레드에서 해당 세션에만 반영한다.
- 저장 직전 디스크 재검증은 감시 성공 여부와 관계없이 수행한다.

## 6.2 복구 이력 정책

| 항목 | 정책 |
|---|---|
| 위치 | `~/Library/Application Support/mde/` 하위 전용 저장소 |
| 문서별 보존 | 최근 20개 중 7일 이내 |
| 전체 용량 | **256 MiB 제안**, 설정 가능 |
| 중복 제거 | 원본 바이트 지문 기준 |
| 정리 순서 | 오래된 일반 복구본부터 |
| 정리 제외 | Reviewed 및 미해결 충돌 보존본 |
| 비활성화 | 장기 복구 이력 비활성화 옵션 |
| 기존 백업 | 기존 `.mde-backup` 삭제하지 않음 |

용량 상한은 기획안에 수치가 없어 초기값으로 제안했다.

이력을 꺼도 저장 충돌 방지는 유지한다. 사용자 선택으로 버릴 버전을 보존할 수 없는 경우에는 파괴적 덮어쓰기를 진행하지 않는다.

## 6.3 검토 기준 우선순위

1. 마지막 검토 버전
2. 직전에 연 버전
3. 사용자 스냅샷
4. Git HEAD
5. 다른 파일

최초 열기를 검토 완료로 간주하지 않는다. 현재 사용할 수 있는 기준과 출처를 화면에 명시한다.

## 6.4 Git HEAD 비교

- 사용자가 선택할 때 로컬 Git 실행
- 저장소 루트와 HEAD 커밋 ID 확인
- 해당 커밋의 문서 blob 읽기
- 기존 문서 디코딩 정책 적용
- 일반 Review와 동일한 diff 엔진 사용
- 미커밋 변경이 포함될 수 있음을 안내
- 네트워크, checkout, stage, commit, push 제외

Git 조회 실패를 빈 문서로 처리하면 전체 문서가 추가된 것처럼 보일 수 있다. 명시적인 기준 조회 실패 상태를 사용한다.

## 6.5 Review UI

```text
기존 표시 모드
[ Edit ] [ Code ] [ Split ]

검토 상태
[ 7 changes ] [ Last reviewed ▾ ]
        │
        ├─ Overview
        │    섹션별 변경 수 / 필터 / 여백 표시
        │
        ├─ Inspect
        │    이전 / 현재 / 토큰 강조
        │
        └─ Resolve
             확인 / 복원 / 직접 편집 / 보류
```

별도의 네 번째 `EditorMode`를 추가하지 않는다.

---

# 7. H1 필수 회귀 테스트 행렬

무손실 판정은 아래 시나리오를 기준으로 한다.

| # | 시나리오 | 기대 결과 | 담당 |
|---|---|---|---|
| 1 | 입력 후 300ms 안에 탭 전환 | 입력 유실 및 다른 탭 오염 없음 | S2, E3 |
| 2 | A의 늦은 flush가 B 활성화 후 도착 | B에 적용되지 않음 | E3 |
| 3 | clean 문서를 외부에서 변경 | 자동 반영 및 이전 내용 비교 가능 | M2, M5 |
| 4 | 파일 원자 교체 두 번 | 감시 재연결 및 최종 내용 반영 | M2 |
| 5 | 에이전트 연속 쓰기 | 마지막 안정된 버전 반영 | M2, M5 |
| 6 | dirty 문서를 외부에서 변경 | 원본 저장 차단 | P3, M5 |
| 7 | 감시 이벤트가 누락된 상태에서 저장 | 저장 직전 재검증으로 차단 | P3 |
| 8 | 수정 시각과 크기가 같은 외부 변경 | 바이트 지문으로 감지 | P3 |
| 9 | 자기 저장 직후 외부 재수정 | 외부 변경을 무시하지 않음 | M5 |
| 10 | 비활성 탭 외부 변경 | 올바른 탭에만 반영 | S2, M5 |
| 11 | 충돌 상태에서 ⌘S | 원본 보존 | S4 |
| 12 | 충돌 상태에서 자동저장 | 원본 보존 | S4 |
| 13 | 충돌 상태에서 활성·비활성 탭 닫기 | 저장 우회 및 무단 닫기 없음 | S4 |
| 14 | 충돌 상태에서 창 닫기·앱 종료 | 종료 취소, 양쪽 버전 유지 | S4 |
| 15 | 원본 삭제·접근 거부 | 임의 재생성 및 빈 내용 덮어쓰기 없음 | P3, M5 |
| 16 | 저장 중 디스크 부족·인코딩 실패 | Local과 dirty 유지 | P3 |
| 17 | 저장 최종 검사 직후 외부 쓰기 | 교체된 이전본 보존 및 경쟁 보고 | P3, T7 |
| 18 | 덮어쓰기 확인 중 재외부변경 | 확인 무효화 및 재확인 | C4, U6 |
| 19 | 한글 조합 중 외부 변경 | 조합 확정 후 안전하게 처리 | E3, Q9 |
| 20 | 이동·이름 변경 후 이전 감시 이벤트 | 이전 경로에 잘못 저장하지 않음 | M5 |
| 21 | 복구 이력 한도 초과 | Reviewed 및 미해결 충돌본 보존 | K2, B2 |
| 22 | 검토 완료 후 일반 저장 | Reviewed 자동 변경 없음 | B6, U8 |

각 테스트는 가능하면 원본 파일의 실제 바이트와 Local, Base, dirty, 복구 가능 여부까지 검증한다.

---

# 8. CI 검증 계획

## 기존 CI 유지

현재 프로젝트의 기본 검증 경로를 활용한다.

```bash
xcodegen generate

xcodebuild test \
  -scheme mde \
  -destination 'platform=macOS' \
  -resultBundlePath build/TestResults.xcresult \
  CODE_SIGNING_ALLOWED=NO
```

## 추가 검증

| 검증 | 실행 시점 | 실패 처리 |
|---|---|---|
| 기존 22개 테스트 | 모든 웨이브 | 통합 중단 |
| 신규 순수 로직 테스트 | 해당 로직 추가 이후 | 통합 중단 |
| 원본 저장 안전성 | W3 이후 | 통합 중단 |
| Preview·Export fixture | W2 이후 | 불일치 시 수정 |
| 실제 파일 감시 통합 | W2 이후 | 실패 및 간헐 실패 원인 확인 |
| 성능 기준선 | W0 | 비교 수치 확보 |
| 성능 회귀 | W5, W9 | 반복 20% 악화 시 원인 격리 |
| 공증 dry-run | N0, 최종 | 실패 시 준비 미완료 |
| XcodeGen 생성물 일치 | W10 | 소스 누락 수정 |

실제 한글 입력기 조합과 VoiceOver의 사용 경험은 자동 테스트만으로 완전히 판정하기 어렵다. 수동 QA 항목으로 분리한다.

---

# 9. 리스크

| 우선순위 | 리스크 | 대응 |
|---|---|---|
| **P0** | 최종 디스크 검사와 파일 교체 사이의 경쟁 | 실제 교체 이전본 보존, 결과 대조, 경쟁 발생 보고 |
| **P0** | 300ms debounce와 늦은 flush에 의한 유실 | 즉시 dirty 처리, 세션 ID 및 revision 검증 |
| **P0** | 탭 닫기·앱 종료의 저장 우회 | 단일 저장 서비스와 전체 진입점 테스트 |
| **P0** | 오래된 diff 범위로 잘못된 문단 복원 | 예상 원문·세션·revision·UTF-16 범위 재검증 |
| **P0** | 한글 조합 중 버퍼 교체 | marked text 상태에서 반영 보류 |
| **P1** | 원자 교체 후 파일 감시 끊김 | 부모 디렉터리 관찰과 감시 재연결 |
| **P1** | 복구 이력으로 민감한 문서가 누적 | 전용 저장소, 보존 한도, 끄기 옵션 |
| **P1** | 대형 문서 diff의 시간·메모리 증가 | 비동기 취소, 성능 예산, 불완전 결과의 복원 금지 |
| **P1** | HTML 통합 과정에서 기존 문법 손실 | fixture 선행, 기존 Swift 변환기 기반 추출 |
| **P1** | Git HEAD를 에이전트 변경 전 상태로 오해 | 기준과 미커밋 변경 포함 가능성 명시 |
| **P1** | CI 재생성 프로젝트와 Git 추적 프로젝트 불일치 | 최종 XcodeGen 생성물 동기화 |
| **P1** | 공증 준비를 실제 배포 성공으로 오인 | 모의 검증과 실제 공증 상태 명확히 구분 |
| **P2** | 병렬 세션이 공용 파일을 임의 수정 | 담당 파일 제한, 웨이브별 소유권 이전 |

가장 중요한 기술적 한계는 외부 프로세스와의 완전한 상호 배제를 보장할 수 없다는 점이다. 출시 조건은 정의된 시나리오에서 조용한 유실이 발생하지 않고 경쟁 발생 시 복구 가능한 상태를 유지하는 것이다.

---

# 10. 최종 완료 기준

## v1.1 Safe Editing

- [ ] 문서별 Base·Local·Disk·Reviewed 분리
- [ ] 외부 변경 자동 감지와 감시 재연결
- [ ] 저장 직전 디스크 재검증
- [ ] 모든 원본 저장 경로 단일화
- [ ] 충돌 비교·사본 저장·디스크 사용·명시 덮어쓰기
- [ ] 앱 전용 복구 이력과 보존 정책
- [ ] 마지막 검토 기준 및 읽기 전용 변경 확인
- [ ] 정의된 충돌 시나리오에서 조용한 덮어쓰기 0건
- [ ] 저장 실패 후 유실 0건
- [ ] 실제 에이전트 변경 30회 이상 관찰
- [ ] 실사용 기록 7일 확보

## v1.2 Review

- [ ] Overview·Inspect·Resolve
- [ ] 섹션·문단·목록·코드·표 단위 diff
- [ ] 인라인 토큰 강조
- [ ] 숫자·링크·체크박스·삭제 필터
- [ ] 확인·복원·직접 편집·보류
- [ ] Undo·Redo
- [ ] 저장과 독립된 검토 완료
- [ ] Git HEAD 읽기 전용 비교
- [ ] 키보드 탐색 및 접근성
- [ ] Preview·Export HTML 공통 fixture 불일치 0건
- [ ] 기존 기능 회귀 테스트 통과

## 배포 준비

- [ ] 서명·공증 스크립트
- [ ] 공증용 별도 CI
- [ ] 인증정보 없는 dry-run
- [ ] 서명·공증 운영 문서
- [ ] README·INDEX·PRODUCT_REVIEW 갱신
- [ ] 최종 macOS CI 통과

실제 공증과 외부 사용자 설치 검증은 인증서 확보 이후 별도 판정한다. 실사용 7일과 실제 변경 관찰 30회 역시 자동 테스트 횟수로 대체하지 않는다.

---

# 11. Codex Terra high 공통 세션 프롬프트

각 작업을 실행할 때 아래 공통 지시문 뒤에 해당 작업표를 붙이면 된다.

```text
너는 mde(macOS SwiftUI + AppKit Markdown Editor) 구현 담당이다.

실행 모델은 Codex Terra high다.

레포의 CLAUDE.md, project.yml, 해당 작업 관련 기존 코드를
먼저 읽고 작업하라.

목표
- 배정된 작업 ID의 구현과 테스트를 완료한다.
- 기존 동작과 코딩 스타일을 유지한다.
- 필요한 범위만 수술적으로 수정한다.

파일 소유권
- 담당 파일 목록에 있는 파일만 수정한다.
- 다른 세션 담당 파일은 읽기 전용으로 취급한다.
- 공용 파일의 추가 수정이 필요하면 필요한 API와 변경점을
  인계사항에 기록한다.
- project.yml 및 mde.xcodeproj 생성물을 임의 수정하지 않는다.

구현 제약
- 전면 재작성 금지.
- NSDocument, TextKit 2 전환 금지.
- 새로운 외부 의존성 추가 금지.
- 새로운 Markdown 문법 추가 금지.
- 기존 SwiftUI, AppKit, Coordinator 패턴 유지.
- 기존 영어 UI 스타일 유지.
- 문서 관련 비동기 응답은 문서 ID와 revision을 검증한다.
- 원본 파일 저장 안전성을 최우선으로 한다.

검증
- 현재 Linux VM에는 swift와 xcodebuild가 없다.
- 순수 로직은 Foundation 중심으로 분리하고 XCTest를 작성한다.
- 실제 빌드 및 XCTest 실행은 GitHub Actions macOS CI에서 한다.
- 실행하지 않은 테스트를 통과했다고 보고하지 않는다.
- 실제 Developer ID 서명, 공증 제출, 릴리스 배포를 하지 않는다.

완료 보고
1. 변경한 파일
2. 구현한 동작
3. 추가한 API 및 다음 세션이 사용하는 방법
4. 추가한 테스트와 테스트별 검증 대상
5. 실제 수행한 검증
6. macOS CI에서 확인할 사항
7. 남은 리스크와 후속 작업 의존성

배정 작업
[해당 작업 ID의 상세 배정표 삽입]
```

---

**실행 권고:** W0의 다섯 작업을 먼저 병렬 착수하고, 이후 W1~W7에서 저장 안전성과 읽기 전용 검토를 완성한다. W8의 부분 복원은 H1 무손실 검증을 통과한 뒤 단독으로 연결한다. 이 순서가 공용 파일 충돌을 피하면서 전체 승인 범위를 구현하기에 적합하다.
