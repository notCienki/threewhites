import CoreTransferable
import PhotosUI
import SwiftUI
import ThreeWhitesCore
import UniformTypeIdentifiers

/// A video picked from Photos when the app cannot reference it in the library: copied into the recordings folder.
struct ImportedMovie: Transferable {
    let fileName: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(AppModel.recordingsDirectory().appendingPathComponent(movie.fileName))
        } importing: { received in
            let name = UUID().uuidString + "." + (received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)
            try FileManager.default.copyItem(at: received.file, to: AppModel.recordingsDirectory().appendingPathComponent(name))
            return ImportedMovie(fileName: name)
        }
    }
}
