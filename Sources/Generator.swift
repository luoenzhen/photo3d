import SwiftUI
import UIKit

@MainActor
final class Generator: ObservableObject {
    enum Phase {
        case idle
        case working(String, Double)
        case ready(URL?) // nil shows the built-in sample
        case failed(String)
    }

    @Published var phase: Phase = .idle
    @Published var photo: UIImage?

    private var work: Task<Void, Never>?
    private let pendingKey = "pendingJobID"

    func choose(_ image: UIImage) {
        photo = image.resized(maxSide: 1536)
        phase = .idle
    }

    func generate(quality: Quality) {
        guard let jpeg = photo?.jpegData(compressionQuality: 0.85) else { return }
        run { client in
            self.phase = .working("Uploading photo…", 0)
            let job = try await client.create(jpeg: jpeg, quality: quality)
            UserDefaults.standard.set(job.id, forKey: self.pendingKey)
            try await self.follow(job.id, client: client)
        }
    }

    /// Picks up a paid job again if iOS closed the app while it was running.
    func resumePending() {
        #if DEBUG
        // Lets the simulator test open a USDZ file without calling Meshy.
        if let path = ProcessInfo.processInfo.environment["PHOTO3D_FILE"] {
            phase = .ready(URL(fileURLWithPath: path))
            return
        }
        #endif
        guard work == nil, let id = UserDefaults.standard.string(forKey: pendingKey) else { return }
        run { client in
            self.phase = .working("Picking up your last model…", 0)
            try await self.follow(id, client: client)
        }
    }

    func showSample() { phase = .ready(nil) }

    func startOver() {
        work?.cancel()
        work = nil
        UserDefaults.standard.removeObject(forKey: pendingKey)
        photo = nil
        phase = .idle
    }

    private func run(_ operation: @escaping @MainActor (MeshyClient) async throws -> Void) {
        let key = Keychain.load()
        guard !key.isEmpty else {
            phase = .failed("Add your Meshy API key in Settings first.")
            return
        }
        work?.cancel()
        work = Task {
            do {
                try await operation(MeshyClient(apiKey: key))
            } catch {
                if !Task.isCancelled { phase = .failed(error.localizedDescription) }
            }
            if !Task.isCancelled { work = nil }
        }
    }

    private func follow(_ id: String, client: MeshyClient) async throws {
        var networkErrors = 0
        while true {
            try Task.checkCancellation()
            do {
                let job = try await client.job(id: id)
                networkErrors = 0
                switch job.status {
                case "SUCCEEDED":
                    phase = .working("Downloading model…", 1)
                    let file = try await client.download(job)
                    try Task.checkCancellation()
                    UserDefaults.standard.removeObject(forKey: pendingKey)
                    phase = .ready(file)
                    return
                case "FAILED", "CANCELED":
                    UserDefaults.standard.removeObject(forKey: pendingKey)
                    throw AppError(message: job.taskError?.message ?? "Meshy could not make this model.")
                case "PENDING":
                    phase = .working("Waiting in the queue…", 0)
                default:
                    phase = .working("Building the 3D model…", (job.progress ?? 0) / 100)
                }
            } catch let error as URLError where error.code != .cancelled {
                // Dropped connections are normal when the phone locks. Keep trying for a while.
                networkErrors += 1
                if networkErrors > 10 { throw error }
            }
            try await Task.sleep(nanoseconds: 4_000_000_000)
        }
    }
}

extension UIImage {
    /// Shrinks the photo and bakes in its rotation.
    func resized(maxSide: CGFloat) -> UIImage {
        let ratio = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: (size.width * ratio).rounded(), height: (size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
