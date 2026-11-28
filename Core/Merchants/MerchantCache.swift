import Foundation

/// Cópia local dos comércios (endereço, informações, coordenadas) para funcionar sem internet.
/// Arquivo JSON em Application Support: para algumas centenas de linhas é mais simples e
/// robusto que um banco; SwiftData entra se surgirem consultas relacionais.
struct MerchantCache {
    let fileURL: URL

    init(fileURL: URL = MerchantCache.defaultURL) {
        self.fileURL = fileURL
    }

    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("merchants-cache.json")
    }

    func load() -> [Merchant] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? JSONDecoder().decode([Merchant].self, from: data)) ?? []
    }

    func save(_ merchants: [Merchant]) {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(merchants)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Cache é só otimização: falhar ao gravar não pode afetar o app.
        }
    }
}
