import SwiftUI

struct OnboardingView: View {
    @ObservedObject var viewModel: MainViewModel

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            VStack(spacing: 12) {
                Image(systemName: "ipad.landscape")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(.tint)

                Text("Connectez votre tablette reMarkable")
                    .font(.title.bold())

                Text("Suivez ces deux étapes simples pour accéder à vos cahiers et documents :")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 16) {
                StepRow(
                    number: "1",
                    icon: "cable.connector",
                    title: "Branchez le câble USB-C",
                    subtitle: "Reliez directement votre tablette reMarkable à votre Mac."
                )

                Divider()

                StepRow(
                    number: "2",
                    icon: "switch.2",
                    title: "Activez « Interface web USB »",
                    subtitle: "Sur la tablette : Réglages > Stockage > Interface web USB (USB web interface)."
                )
            }
            .padding(20)
            .frame(maxWidth: 480)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.separator.opacity(0.5), lineWidth: 1)
            )

            if let errorMessage = viewModel.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Recherche automatique de la tablette (10.11.99.1)…")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack {
                Text("Astuce : gardez l'écran de la tablette allumé pendant le transfert.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Mode démo") {
                    viewModel.toggleDemoMode()
                }
                .buttonStyle(.link)
                .font(.caption)
                .help("Tester l'application avec des dossiers fictifs sans tablette branchée.")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct StepRow: View {
    let number: String
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 30, height: 30)
                Text(number)
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .foregroundStyle(.secondary)
                    Text(title)
                        .font(.headline)
                }
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
