import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: MainViewModel

    var body: some View {
        Group {
            switch viewModel.screenState {
            case .disconnected:
                OnboardingView(viewModel: viewModel)
            case .loadingTree:
                VStack(spacing: 14) {
                    ProgressView()
                        .controlSize(.large)
                    Text("Lecture des dossiers de la tablette…")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready:
                BrowserView(viewModel: viewModel)
            case .exporting, .pausedOnDisconnect, .finished:
                ExportProgressView(viewModel: viewModel)
            }
        }
        .frame(minWidth: 680, minHeight: 480)
        .onAppear {
            viewModel.startMonitoring()
        }
        .onDisappear {
            viewModel.stopMonitoring()
        }
    }
}
