import SwiftUI

struct BrowserView: View {
    @ObservedObject var viewModel: MainViewModel

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            treeContent
            Divider()
            footerBar
        }
    }

    private var headerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(viewModel.isDemoMode ? Color.orange : Color.green)
                    .frame(width: 9, height: 9)
                Text(viewModel.isDemoMode ? "Mode démo actif" : "reMarkable connectée")
                    .font(.headline)
            }

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Rechercher…", text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .frame(width: 170)
                if !viewModel.searchText.isEmpty {
                    Button {
                        viewModel.searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 7))

            Button {
                viewModel.refreshTree()
            } label: {
                Label("Actualiser", systemImage: "arrow.clockwise")
            }
            .help("Recharger la liste des documents depuis la tablette")

            if viewModel.isDemoMode {
                Button("Quitter démo") {
                    viewModel.toggleDemoMode()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var treeContent: some View {
        if viewModel.displayedNodes.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "folder")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(.secondary)
                Text(viewModel.searchText.isEmpty ? "Aucun document sur la tablette." : "Aucun résultat pour « \(viewModel.searchText) ».")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(viewModel.displayedNodes, children: \.children) { node in
                NodeRow(
                    node: node,
                    selectionState: viewModel.selectionState(for: node),
                    onToggle: { viewModel.toggleSelection(for: node) }
                )
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
        }
    }

    private var footerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Button("Tout cocher") {
                    viewModel.selectAll()
                }
                .disabled(viewModel.totalDocumentCount == 0)

                Button("Tout décocher") {
                    viewModel.deselectAll()
                }
                .disabled(viewModel.selectedDocumentCount == 0)

                Text("\(viewModel.selectedDocumentCount) / \(viewModel.totalDocumentCount) sélectionné(s)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            Spacer()

            Picker("Doublons :", selection: $viewModel.conflictPolicy) {
                ForEach(ConflictPolicy.allCases) { policy in
                    Text(policy.label).tag(policy)
                }
            }
            .labelsHidden()
            .frame(width: 210)
            .help("Comportement si un fichier PDF du même nom existe déjà sur votre Mac")

            Button {
                viewModel.chooseFolderAndExport()
            } label: {
                Label("Exporter vers le Mac…", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(viewModel.selectedDocumentCount == 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct NodeRow: View {
    let node: RMNode
    let selectionState: SelectionState
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: checkboxIcon)
                    .font(.system(size: 16))
                    .foregroundStyle(checkboxColor)
            }
            .buttonStyle(.plain)

            Image(systemName: itemIcon)
                .foregroundStyle(node.isFolder ? Color.accentColor : Color.secondary)
                .frame(width: 18)

            Text(node.name)
                .lineLimit(1)

            Spacer()

            if node.isFolder {
                Text("\(node.documentCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
            } else if let fileType = node.fileType, !fileType.isEmpty {
                Text(fileType.uppercased())
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary.opacity(0.7), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture {
            onToggle()
        }
    }

    private var checkboxIcon: String {
        switch selectionState {
        case .off: return "square"
        case .mixed: return "minus.square.fill"
        case .on: return "checkmark.square.fill"
        }
    }

    private var checkboxColor: Color {
        switch selectionState {
        case .off: return .secondary
        case .mixed, .on: return .accentColor
        }
    }

    private var itemIcon: String {
        if node.isFolder {
            return "folder.fill"
        }
        switch node.fileType?.lowercased() {
        case "pdf": return "doc.richtext"
        case "epub": return "book.closed"
        default: return "note.text"
        }
    }
}
