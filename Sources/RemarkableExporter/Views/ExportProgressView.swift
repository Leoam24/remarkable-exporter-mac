import SwiftUI

struct ExportProgressView: View {
    @ObservedObject var viewModel: MainViewModel

    var body: some View {
        VStack(spacing: 22) {
            Spacer()

            switch viewModel.screenState {
            case .exporting:
                exportingContent
            case .pausedOnDisconnect:
                pausedContent
            case .finished:
                finishedContent
            default:
                EmptyView()
            }

            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var exportingContent: some View {
        VStack(spacing: 18) {
            Image(systemName: "arrow.down.doc")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.tint)

            Text("Exportation en cours…")
                .font(.title2.bold())

            VStack(spacing: 8) {
                ProgressView(
                    value: Double(viewModel.exportCurrentIndex),
                    total: Double(max(viewModel.exportTotalCount, 1))
                )
                .frame(maxWidth: 420)

                HStack {
                    Text(viewModel.exportCurrentFileName.isEmpty ? "Préparation…" : viewModel.exportCurrentFileName)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text("\(viewModel.exportCurrentIndex) / \(viewModel.exportTotalCount)")
                        .monospacedDigit()
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)
            }

            Text("La tablette convertit vos annotations en PDF. Gardez l'écran allumé.")
                .font(.caption)
                .foregroundStyle(.tertiary)

            Button("Annuler") {
                viewModel.cancelExport()
            }
            .padding(.top, 6)
        }
    }

    private var pausedContent: some View {
        VStack(spacing: 16) {
            Image(systemName: "pause.circle.fill")
                .font(.system(size: 46))
                .foregroundStyle(.orange)

            Text("Connexion perdue pendant l'export")
                .font(.title2.bold())

            Text("La tablette s'est probablement mise en veille ou a été débranchée.\nRéactivez « Interface web USB » dans Réglages > Stockage puis cliquez sur Reprendre.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            if let result = viewModel.lastExportResult {
                Text("\(result.exportedURLs.count) fichier(s) déjà enregistré(s) · \(result.remainingItems.count) restant(s)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Button("Revenir à la liste") {
                    viewModel.returnToBrowser()
                }
                Button("Reprendre l'export") {
                    viewModel.resumeExport()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 4)
        }
    }

    private var finishedContent: some View {
        VStack(spacing: 16) {
            let failures = viewModel.lastExportResult?.failures ?? []
            Image(systemName: failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(failures.isEmpty ? Color.green : Color.orange)

            Text(failures.isEmpty ? "Exportation terminée !" : "Exportation terminée avec des avertissements")
                .font(.title2.bold())

            if let result = viewModel.lastExportResult {
                VStack(spacing: 4) {
                    Text("\(result.exportedURLs.count) fichier(s) PDF enregistré(s)")
                        .font(.body)
                    if result.skippedCount > 0 {
                        Text("\(result.skippedCount) fichier(s) existant(s) ignoré(s)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                if !result.failures.isEmpty {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(result.failures) { failure in
                                Text("• \(failure.name) : \(failure.message)")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: 460, maxHeight: 110)
                    .padding(10)
                    .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                }
            }

            HStack(spacing: 12) {
                Button("Nouvel export") {
                    viewModel.returnToBrowser()
                }

                Button {
                    viewModel.revealInFinder()
                } label: {
                    Label("Afficher dans le Finder", systemImage: "folder")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 6)
        }
    }
}
