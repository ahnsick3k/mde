import SwiftUI

struct ReviewPanelView: View {
    let changes: [ParagraphDiff.Change]
    let baselineLabel: String
    let onRestore: (ParagraphDiff.Change) -> Void
    let onComplete: () -> Void
    let onClose: () -> Void

    @State private var filter: ReviewFilter = .all
    @State private var selection: Int?
    @State private var statuses: [Int: ReviewStatus] = [:]

    init(changes: [ParagraphDiff.Change], baselineLabel: String,
         onRestore: @escaping (ParagraphDiff.Change) -> Void,
         onComplete: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.changes = changes
        self.baselineLabel = baselineLabel
        self.onRestore = onRestore
        self.onComplete = onComplete
        self.onClose = onClose
    }

    private enum ReviewFilter: String, CaseIterable, Identifiable {
        case all = "전체", deletion = "삭제", number = "숫자", link = "링크", checkbox = "체크박스"
        var id: String { rawValue }

        var modelFilter: ParagraphDiff.Filter? {
            switch self {
            case .all: return nil
            case .deletion: return .deletion
            case .number: return .number
            case .link: return .link
            case .checkbox: return .checkbox
            }
        }
    }

    private enum ReviewStatus: String {
        case confirmed = "확인", deferred = "보류"
    }

    private var visibleIndices: [Int] {
        changes.indices.filter { index in
            guard let modelFilter = filter.modelFilter else { return true }
            return changes[index].filters.contains(modelFilter)
        }
    }

    // A value signature resets index-based state whenever the supplied changes change.
    private var changeSignature: [String] {
        var signatures: [String] = []
        signatures.reserveCapacity(changes.count)
        for change in changes {
            let kind: String
            switch change.kind {
            case .added: kind = "+"
            case .deleted: kind = "-"
            case .modified: kind = "~"
            }
            let parts: [String] = [
                kind,
                change.old?.section ?? "",
                change.old?.text ?? "",
                change.new?.section ?? "",
                change.new?.text ?? ""
            ]
            var signature = ""
            for part in parts {
                signature += "\(part.utf8.count):\(part)"
            }
            signatures.append(signature)
        }
        return signatures
    }

    private var confirmedCount: Int {
        statuses.values.reduce(0) { $0 + ($1 == .confirmed ? 1 : 0) }
    }

    private var deferredCount: Int {
        statuses.values.reduce(0) { $0 + ($1 == .deferred ? 1 : 0) }
    }

    private var sections: [(name: String, count: Int)] {
        var names: [String] = []
        var counts: [String: Int] = [:]
        for change in changes {
            let name = change.new?.section ?? change.old?.section ?? "섹션 없음"
            if counts[name] == nil { names.append(name) }
            counts[name, default: 0] += 1
        }
        return names.map { (name: $0, count: counts[$0] ?? 0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("변경 검토").font(.title2.bold())
                Spacer()
                Button("닫기", action: onClose)
                    .accessibilityLabel("검토 패널 닫기")
            }
            Text("기준: \(baselineLabel)")
                .foregroundColor(.secondary)
                .accessibilityLabel("검토 기준: \(baselineLabel)")

            overview
            Divider()
            HStack(alignment: .top, spacing: 16) {
                changeList
                    .frame(minWidth: 220, idealWidth: 280, maxWidth: 340, maxHeight: .infinity)
                Divider()
                inspection
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            Divider()
            HStack {
                Text("확인 \(confirmedCount) · 보류 \(deferredCount)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("검토 완료", action: onComplete)
                    .accessibilityLabel("검토 완료")
            }
        }
        .padding(20)
        .frame(minWidth: 720, minHeight: 520)
        .onAppear { selection = visibleIndices.first }
        .onChange(of: filter) { _ in selectVisibleChange() }
        .onChange(of: changeSignature) { _ in
            statuses = [:]
            selection = visibleIndices.first
        }
        .onExitCommand(perform: onClose)
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Overview · 개요").font(.headline)
            Text("변경 \(changes.count)개")
            if !sections.isEmpty {
                Text("섹션별 분포")
                    .font(.subheadline.weight(.semibold))
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(sections, id: \.name) { section in
                            Text("\(section.name): \(section.count)개")
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.secondary.opacity(0.1))
                                .cornerRadius(6)
                        }
                    }
                }
            }
            Picker("변경 필터", selection: $filter) {
                ForEach(ReviewFilter.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("변경 필터")
        }
    }

    private var changeList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("변경 목록 · \(visibleIndices.count)개").font(.headline)
            if visibleIndices.isEmpty {
                Text("표시할 변경이 없습니다.")
                    .foregroundColor(.secondary)
            } else {
                List(selection: $selection) {
                    ForEach(visibleIndices, id: \.self) { index in
                        let change = changes[index]
                        HStack(alignment: .top, spacing: 8) {
                            Text(marker(for: change.kind))
                                .fontWeight(.bold)
                                .foregroundColor(color(for: change.kind))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(change.new?.text ?? change.old?.text ?? "내용 없음")
                                    .lineLimit(2)
                                Text("\(kindLabel(for: change.kind)) · \(statuses[index]?.rawValue ?? "미검토")")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .tag(index)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(kindLabel(for: change.kind)), \(statuses[index]?.rawValue ?? "미검토"), \(change.new?.text ?? change.old?.text ?? "내용 없음")")
                    }
                }
                .accessibilityLabel("변경 목록")
            }
        }
    }

    private var inspection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Inspect · 변경 살펴보기").font(.headline)
            if let index = selection, changes.indices.contains(index), visibleIndices.contains(index) {
                let change = changes[index]
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        textBlock(title: "− 이전", text: change.old?.text, ranges: change.oldHighlights, color: .red)
                        textBlock(title: "＋ 현재", text: change.new?.text, ranges: change.newHighlights, color: .green)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("Resolve · 검토 처리").font(.headline)
                HStack {
                    Button("확인") { statuses[index] = .confirmed }
                        .accessibilityLabel("선택한 변경 확인")
                    Button("이전 내용 복원") { onRestore(change) }
                        .accessibilityLabel("선택한 변경의 이전 내용 복원")
                    Button("직접 편집", action: onClose)
                        .accessibilityLabel("검토 패널을 닫고 직접 편집")
                    Button("보류") { statuses[index] = .deferred }
                        .accessibilityLabel("선택한 변경 보류")
                }
            } else {
                Text("목록에서 변경을 선택하세요.")
                    .foregroundColor(.secondary)
            }
        }
    }

    private func textBlock(title: String, text: String?, ranges: [NSRange], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            if let text = text {
                highlightedText(text, ranges: ranges, color: color)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("내용 없음").foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func highlightedText(_ text: String, ranges: [NSRange], color: Color) -> Text {
        let validRanges = ranges.compactMap { Range($0, in: text) }
            .filter { !$0.isEmpty }
            .sorted { $0.lowerBound < $1.lowerBound }
        var result = Text("")
        var cursor = text.startIndex
        for range in validRanges {
            guard range.lowerBound >= cursor else { continue }
            result = result + Text(String(text[cursor..<range.lowerBound]))
            result = result + Text(String(text[range])).bold().foregroundColor(color)
            cursor = range.upperBound
        }
        return result + Text(String(text[cursor...]))
    }

    private func selectVisibleChange() {
        if let selection = selection, visibleIndices.contains(selection) { return }
        selection = visibleIndices.first
    }

    private func marker(for kind: ParagraphDiff.Kind) -> String {
        switch kind {
        case .added: return "＋"
        case .deleted: return "−"
        case .modified: return "～"
        }
    }

    private func kindLabel(for kind: ParagraphDiff.Kind) -> String {
        switch kind {
        case .added: return "추가"
        case .deleted: return "삭제"
        case .modified: return "수정"
        }
    }

    private func color(for kind: ParagraphDiff.Kind) -> Color {
        switch kind {
        case .added: return .green
        case .deleted: return .red
        case .modified: return .blue
        }
    }
}
