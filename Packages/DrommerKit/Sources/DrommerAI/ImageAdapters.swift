import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Generate Image on each image service (PROVIDERS: OpenAI, Google Gemini, fal beside OpenRouter; Hedra waits for
/// Anders). Read on the providers' pages on 2026-11-27. Pictures go as bytes or data URIs, never by a link the service
/// fetches from the app, and never through fal's storage, which is public by default (rule 10). The price question and
/// allowPaid/allowUnknownPrice are the caller's, as before.
public extension Provider {
    /// One picture (PNG, JPEG or WebP bytes) from the prompt, starting from `base` when given.
    func generateImage(prompt: String, base: Data?, model: String, key: String, send: @escaping Send) async throws(AIError) -> Data {
        guard !key.isEmpty else { throw AIError(.noKey, "Add a \(name) key in Settings.") }
        switch imageAdapter {
        case .openRouter?:
            return try await ImageAI.generate(prompt: prompt, base: base, model: model, key: key, send: send)
        case .openAIImages?:
            // /v1/images/generations, or /v1/images/edits with the picture as a base64 data URL in `images[].image_url`;
            // GPT image models "always return base64" (data[].b64_json).
            var body: [String: Any] = ["model": model, "prompt": prompt, "n": 1, "size": "1536x1024", "output_format": "png"]
            if let base { body["images"] = [["image_url": "data:\(ImageData.mime(base));base64,\(base.base64EncodedString())"]] }
            let url = URL(string: baseURL + (base == nil ? "/images/generations" : "/images/edits"))!
            let obj = try await Wire.post(url, headers: Wire.bearer(key), body: body, timeout: 180, provider: name, send: send)
            guard let b64 = ((obj["data"] as? [[String: Any]])?.first?["b64_json"] as? String), let data = Data(base64Encoded: b64) else {
                throw AIError(.unreadable, "\(name) gave no picture.")
            }
            return data
        case .geminiGenerateContent?:
            // generateContent with the picture as inline base64 data; responseModalities IMAGE; the picture back in a
            // part's inlineData (the REST field is snake_case in requests; both spellings are read back).
            var parts: [[String: Any]] = [["text": prompt]]
            if let base { parts.append(["inline_data": ["mime_type": ImageData.mime(base), "data": base.base64EncodedString()]]) }
            let body: [String: Any] = ["contents": [["parts": parts]],
                                       "generationConfig": ["responseModalities": ["IMAGE"], "imageConfig": ["aspectRatio": "16:9"]]]
            let url = URL(string: "https://generativelanguage.googleapis.com/v1/models/\(model):generateContent")!
            let obj = try await Wire.post(url, headers: ["x-goog-api-key": key], body: body, timeout: 180, provider: name, send: send)
            let answerParts = (((obj["candidates"] as? [[String: Any]])?.first?["content"] as? [String: Any])?["parts"] as? [[String: Any]]) ?? []
            for part in answerParts {
                let inline = (part["inlineData"] as? [String: Any]) ?? (part["inline_data"] as? [String: Any])
                if let b64 = inline?["data"] as? String, let data = Data(base64Encoded: b64) { return data }
            }
            let said = answerParts.compactMap { $0["text"] as? String }.joined(separator: " ")
            throw AIError(.unreadable, "\(name) gave no picture. \(said)")
        case .falSync?:
            // fal.run holds the connection ("no queue and no status polling"); sync_mode returns the picture as a data
            // URI; an input picture as a data URI, made small first (fal: data URIs aren't for large files).
            var body: [String: Any] = ["prompt": prompt, "num_images": 1, "aspect_ratio": "16:9", "output_format": "png", "sync_mode": true]
            if let base { body["image_urls"] = ["data:image/jpeg;base64,\(ImageData.smallJPEG(base, maxPixels: 1024).base64EncodedString())"] }
            let url = URL(string: "\(baseURL)/\(model)\(base == nil ? "" : "/edit")")!
            let obj = try await Wire.post(url, headers: ["Authorization": "Key \(key)"], body: body, timeout: 180, provider: name, send: send)
            guard let link = (obj["images"] as? [[String: Any]])?.first?["url"] as? String else { throw AIError(.unreadable, "\(name) gave no picture.") }
            // Only a data URI is taken: a link would be a file in fal's public storage, which Drömmer doesn't use.
            guard link.hasPrefix("data:"), let comma = link.firstIndex(of: ","), let data = Data(base64Encoded: String(link[link.index(after: comma)...])) else {
                throw AIError(.unreadable, "\(name) answered with a link instead of the picture; Drömmer takes only the picture itself.")
            }
            return data
        case .hedraJobs?:
            return try await hedraImage(prompt: prompt, base: base, model: model, key: key, send: send)
        case nil:
            throw AIError(.unreadable, "\(name) doesn't make pictures.")
        }
    }
}

/// Hedra's v3 jobs: the picture up as bytes (multipart `file`, never a link to the app), the job submitted with it,
/// its status polled until COMPLETED or FAILED, then the presigned output downloaded.
enum Hedra {
    /// Seconds between status reads (tests set 0).
    nonisolated(unsafe) static var pollInterval: Double = 2
    static let limit: Double = 300
}

extension Provider {
    func hedraImage(prompt: String, base: Data?, model: String, key: String, send: @escaping Send) async throws(AIError) -> Data {
        let auth = ["Authorization": "Key \(key)"]
        var input: [String: Any] = ["prompt": prompt, "aspect_ratio": "16:9", "resolution": "1K", "output_format": "png"]
        if let base {
            let handle = try await upload(base, auth: auth, send: send)
            input["images"] = [["source": "url", "url": handle]]
        }
        let job = try await Wire.post(URL(string: "\(baseURL)/models/\(model)")!, headers: auth, body: ["input": input], timeout: 60, provider: name, send: send)
        guard let id = job["job_id"] as? String else { throw AIError(.unreadable, "\(name) started no job.") }
        var waited = 0.0
        while true {
            let status = try await get(URL(string: "\(baseURL)/jobs/\(id)/status")!, auth: auth, send: send)
            let state = status["status"] as? String ?? ""
            if state == "COMPLETED" || state == "FAILED" { break }
            guard waited < Hedra.limit else { throw AIError(.network, "\(name) didn't finish within \(Int(Hedra.limit)) s.") }
            do { try await Task.sleep(for: .seconds(Hedra.pollInterval)) } catch { throw AIError(.canceled, "Stopped.") }
            waited += max(Hedra.pollInterval, 1)
        }
        let full = try await get(URL(string: "\(baseURL)/jobs/\(id)")!, auth: auth, send: send)
        if full["status"] as? String == "FAILED" {
            throw AIError(.http, "\(name): \(((full["error"] as? [String: Any])?["message"] as? String) ?? "the job failed")")
        }
        guard let link = (full["outputs"] as? [[String: Any]])?.first(where: { $0["status"] as? String == "COMPLETED" })?["url"] as? String,
              let url = URL(string: link) else { throw AIError(.unreadable, "\(name) gave no picture.") }
        // A presigned download of the result: no key goes with it.
        var r = URLRequest(url: url)
        r.timeoutInterval = 60
        do {
            let (data, http) = try await send(r)
            guard http.statusCode == 200, !data.isEmpty else { throw AIError(.http, "\(name): the picture couldn't be downloaded (HTTP \(http.statusCode)).") }
            return data
        } catch let e as AIError { throw e } catch { throw AIError(.network, "\(name) couldn't be reached: \(error.localizedDescription)") }
    }

    /// POST /v3/files, multipart with one field `file`; the answer's `url` is the handle, passed back verbatim.
    private func upload(_ data: Data, auth: [String: String], send: @escaping Send) async throws(AIError) -> String {
        let boundary = "drommer-\(UUID().uuidString)"
        var body = Data()
        let mime = ImageData.mime(data)
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"picture.\(mime == "image/jpeg" ? "jpg" : "png")\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var r = URLRequest(url: URL(string: "\(baseURL)/files")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 120
        r.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        for (k, v) in auth { r.setValue(v, forHTTPHeaderField: k) }
        r.httpBody = body
        let answer: Data, http: HTTPURLResponse
        do { (answer, http) = try await send(r) } catch { throw AIError(.network, "\(name) couldn't be reached: \(error.localizedDescription)") }
        let obj = (try? JSONSerialization.jsonObject(with: answer)) as? [String: Any]
        guard (200..<300).contains(http.statusCode), let url = obj?["url"] as? String else {
            throw AIError(.http, "\(name): \(Wire.words(obj) ?? "the picture couldn't be uploaded (HTTP \(http.statusCode))")")
        }
        return url
    }

    private func get(_ url: URL, auth: [String: String], send: @escaping Send) async throws(AIError) -> [String: Any] {
        var r = URLRequest(url: url)
        r.timeoutInterval = 30
        for (k, v) in auth { r.setValue(v, forHTTPHeaderField: k) }
        let data: Data, http: HTTPURLResponse
        do { (data, http) = try await send(r) } catch {
            if error is CancellationError { throw AIError(.canceled, "Stopped.") }
            throw AIError(.network, "\(name) couldn't be reached: \(error.localizedDescription)")
        }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard http.statusCode == 200, let obj else { throw AIError(.http, "\(name): \(Wire.words(obj) ?? "HTTP \(http.statusCode)")") }
        return obj
    }
}

/// A picture's media type and a small copy of it, for the services that take a picture inline.
enum ImageData {
    static func mime(_ data: Data) -> String {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if data.starts(with: [0xFF, 0xD8]) { return "image/jpeg" }
        if data.count > 12, data[8..<12] == Data("WEBP".utf8) { return "image/webp" }
        return "image/png"
    }

    /// At most `maxPixels` on the longest side, as JPEG (the picture itself if it can't be read).
    static func smallJPEG(_ data: Data, maxPixels: Int) -> Data {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                       kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                                                                       kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return data }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return data }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : data
    }
}
