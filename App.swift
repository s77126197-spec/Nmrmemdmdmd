import SwiftUI
import PhotosUI

@main
struct MeterApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct Record: Identifiable, Codable {
    var id = UUID()
    var street: String
    var reading: String
    var date = Date()
}

let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
func photoURL(_ id: UUID) -> URL { docs.appendingPathComponent("\(id.uuidString).jpg") }

final class Store: ObservableObject {
    private let file = docs.appendingPathComponent("records.json")
    @Published var records: [Record] = [] {
        didSet { try? JSONEncoder().encode(records).write(to: file, options: .atomic) }
    }
    init() {
        if let data = try? Data(contentsOf: file),
           let saved = try? JSONDecoder().decode([Record].self, from: data) {
            records = saved
        }
    }
}

struct ContentView: View {
    @StateObject private var store = Store()
    @State private var adding = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Button { adding = true } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 90))
                }
                NavigationLink {
                    LibraryView(store: store)
                } label: {
                    Label("Библиотека счётчиков", systemImage: "books.vertical")
                }
                .buttonStyle(.borderedProminent)
            }
            .navigationTitle("Счётчики")
            .sheet(isPresented: $adding) { AddView(store: store) }
        }
    }
}

struct LibraryView: View {
    @ObservedObject var store: Store
    @State private var adding = false

    var body: some View {
            List {
                ForEach(store.records) { r in
                    HStack(spacing: 12) {
                        if let img = UIImage(contentsOfFile: photoURL(r.id).path) {
                            NavigationLink {
                                Image(uiImage: img).resizable().scaledToFit()
                            } label: {
                                Image(uiImage: img).resizable().scaledToFill()
                                    .frame(width: 64, height: 64).clipped().cornerRadius(8)
                            }.frame(width: 90)
                        }
                        VStack(alignment: .leading) {
                            Text(r.street).font(.headline)
                            Text("Показания: \(r.reading)")
                            Text(r.date, style: .date).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    offsets.forEach { try? FileManager.default.removeItem(at: photoURL(store.records[$0].id)) }
                    store.records.remove(atOffsets: offsets)
                }
            }
            .navigationTitle("Библиотека")
            .toolbar { Button { adding = true } label: { Image(systemName: "plus") } }
            .sheet(isPresented: $adding) { AddView(store: store) }
    }
}

struct AddView: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var street = ""
    @State private var reading = ""
    @State private var image: UIImage?
    @State private var item: PhotosPickerItem?
    @State private var camera = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Фото счётчика") {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220)
                    }
                    Button("Сфотографировать") { camera = true }
                    PhotosPicker("Выбрать из галереи", selection: $item, matching: .images)
                }
                Section("Данные") {
                    TextField("Улица, дом", text: $street)
                    TextField("Цифры на счётчике", text: $reading).keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Новая запись")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить", action: save)
                        .disabled(image == nil || street.isEmpty || reading.isEmpty)
                }
            }
            .onChange(of: item) { newItem in
                Task { @MainActor in
                    if let data = try? await newItem?.loadTransferable(type: Data.self) {
                        image = UIImage(data: data)
                    }
                }
            }
            .fullScreenCover(isPresented: $camera) { Camera(image: $image).ignoresSafeArea() }
        }
    }

    private func save() {
        let record = Record(street: street, reading: reading)
        try? image?.jpegData(compressionQuality: 0.7)?.write(to: photoURL(record.id))
        store.records.insert(record, at: 0)
        dismiss()
    }
}

struct Camera: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: Camera
        init(_ parent: Camera) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            parent.image = info[.originalImage] as? UIImage
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
