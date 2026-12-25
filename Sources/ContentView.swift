import PhotosUI
import SwiftUI

struct ContentView: View {
    @StateObject private var generator = Generator()
    @AppStorage("quality") private var quality = Quality.draft
    @State private var pickedItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showSettings = false
    @State private var resetCount = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                stage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                controls
            }
            .padding()
            .navigationTitle("Photo3D")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .fullScreenCover(isPresented: $showCamera) {
            CameraView { generator.choose($0) }.ignoresSafeArea()
        }
        .onChange(of: pickedItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    generator.choose(image)
                } else {
                    generator.phase = .failed("That photo could not be opened.")
                }
                pickedItem = nil
            }
        }
        .onAppear { generator.resumePending() }
    }

    @ViewBuilder private var stage: some View {
        switch generator.phase {
        case .ready(let file):
            ModelView(file: file, resetCount: resetCount)
                .id(file)
                .overlay(alignment: .bottom) {
                    Text("Drag to rotate · two fingers to move · pinch to zoom")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(12)
                        .allowsHitTesting(false)
                }
        case .working(let message, let progress):
            VStack(spacing: 16) {
                photoPreview
                ProgressView(value: min(max(progress, 0), 1))
                Text(message).foregroundStyle(.secondary)
            }
            .padding(24)
        case .failed(let message):
            VStack(spacing: 16) {
                photoPreview
                Label(message, systemImage: "exclamationmark.triangle")
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        case .idle:
            if generator.photo != nil {
                photoPreview.padding(24)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "cube.transparent").font(.system(size: 64)).foregroundStyle(.tint)
                    Text("Photograph one item on a plain background").multilineTextAlignment(.center)
                    Button("Try the 3D viewer with a sample") { generator.showSample() }
                }
                .padding(24)
            }
        }
    }

    @ViewBuilder private var photoPreview: some View {
        if let photo = generator.photo {
            Image(uiImage: photo).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    @ViewBuilder private var controls: some View {
        switch generator.phase {
        case .working:
            Button("Stop waiting", role: .cancel) { generator.startOver() }
                .buttonStyle(.bordered).controlSize(.large)
        case .ready(let file):
            HStack {
                Button("Reset view") { resetCount += 1 }
                if let file { ShareLink("Share", item: file) }
                Button("New photo") { generator.startOver() }.buttonStyle(.borderedProminent)
            }
            .buttonStyle(.bordered).controlSize(.large)
        case .idle, .failed:
            VStack(spacing: 12) {
                HStack {
                    PhotosPicker(selection: $pickedItem, matching: .images) {
                        Label("Choose photo", systemImage: "photo").frame(maxWidth: .infinity)
                    }
                    Button { showCamera = true } label: {
                        Label("Take photo", systemImage: "camera").frame(maxWidth: .infinity)
                    }
                    .disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                }
                .buttonStyle(.bordered)
                if generator.photo != nil {
                    Picker("Quality", selection: $quality) {
                        ForEach(Quality.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Button { generator.generate(quality: quality) } label: {
                        Text("Make 3D model").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .controlSize(.large)
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = Keychain.load()
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("API key", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Link("Get a key from Meshy", destination: URL(string: "https://www.meshy.ai/developers/keys")!)
                } header: {
                    Text("Meshy")
                } footer: {
                    Text("Stored in this iPhone's Keychain. Photos you convert are sent to Meshy.")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if Keychain.save(key.trimmingCharacters(in: .whitespacesAndNewlines)) {
                            dismiss()
                        } else {
                            saveFailed = true
                        }
                    }
                }
            }
            .alert("The key could not be saved.", isPresented: $saveFailed) {}
        }
    }
}
