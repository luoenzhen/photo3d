import Foundation

enum Quality: String, CaseIterable, Identifiable {
    case draft, standard
    var id: String { rawValue }
    var title: String { self == .draft ? "Draft · 15 credits" : "Best · 30 credits" }
    var model: String { self == .draft ? "meshy-6-lite" : "latest" }
    var textureModel: String { self == .draft ? "meshy-6-lite" : "meshy-7" }
}

struct AppError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Meshy Image to 3D, API v2: https://docs.meshy.ai/en/api/v2/image-to-3d
struct MeshyClient {
    let apiKey: String
    private let base = URL(string: "https://api.meshy.ai/openapi/v2/")!

    struct Job: Decodable {
        struct Output: Decodable {
            let modelURLs: [String: String?]?
            enum CodingKeys: String, CodingKey { case modelURLs = "model_urls" }
        }
        struct Failure: Decodable { let message: String? }

        let id: String
        let status: String
        let progress: Double?
        let output: Output?
        let taskError: Failure?
        enum CodingKeys: String, CodingKey {
            case id, status, progress, output
            case taskError = "task_error"
        }
    }

    private struct CreateRequest: Encodable {
        let image_url: String
        let ai_model: String
        let texture_model: String
        let should_remesh = true
        let target_polycount = 50_000 // keeps the model light enough for a phone
        let target_formats = ["usdz"]
    }

    private struct ServerError: Decodable { let message: String? }

    func create(jpeg: Data, quality: Quality) async throws -> Job {
        var request = URLRequest(url: base.appendingPathComponent("image-to-3d"))
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(CreateRequest(
            image_url: "data:image/jpeg;base64," + jpeg.base64EncodedString(),
            ai_model: quality.model,
            texture_model: quality.textureModel
        ))
        return try await send(request)
    }

    func job(id: String) async throws -> Job {
        try await send(URLRequest(url: base.appendingPathComponent("tasks/\(id)")))
    }

    /// Downloads the finished model into Documents, so it also shows in the Files app.
    func download(_ job: Job) async throws -> URL {
        guard let entry = job.output?.modelURLs?["usdz"], let link = entry,
              let url = URL(string: link) else {
            throw AppError(message: "Meshy finished but returned no USDZ file.")
        }
        // This is a pre-signed link, so the API key must not be sent with it.
        let (temporary, response) = try await URLSession.shared.download(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw AppError(message: "The 3D model could not be downloaded.")
        }
        let folder = try FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let destination = folder.appendingPathComponent("model-\(job.id).usdz")
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: temporary, to: destination)
        return destination
    }

    private func send(_ original: URLRequest) async throws -> Job {
        var request = original
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            // Temporary server trouble: reported as a network error so polling retries.
            if code == 429 || code >= 500 { throw URLError(.badServerResponse) }
            let detail = (try? JSONDecoder().decode(ServerError.self, from: data))?.message
            switch code {
            case 401: throw AppError(message: "Meshy rejected the API key. Check it in Settings.")
            case 402: throw AppError(message: "Meshy needs a paid plan or more credits. " + (detail ?? ""))
            default: throw AppError(message: detail ?? "Meshy returned error \(code).")
            }
        }
        return try JSONDecoder().decode(Job.self, from: data)
    }
}
