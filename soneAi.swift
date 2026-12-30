import SwiftUI

@main
struct soneAiApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct Message: Identifiable {
    let id = UUID()
    let text: String
    let isUser: Bool
}

struct ContentView: View {
    @AppStorage("apiKey") private var apiKey = ""
    @AppStorage("baseURL") private var baseURL = "https://aliyuncs.com"
    @AppStorage("modelName") private var modelName = "qwen-plus"
    
    @State private var messages: [Message] = [
        Message(text: "Привет! Я soneAi (Qwen). Нажми ⚙️ в углу, вставь API-ключ и задай вопрос.", isUser: false)
    ]
    @State private var inputText = ""
    @State private var isLoading = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            VStack {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(messages) { msg in
                                HStack {
                                    if msg.isUser { Spacer() }
                                    Text(msg.text)
                                        .padding(12)
                                        .background(msg.isUser ? Color.blue : Color(.secondarySystemBackground))
                                        .foregroundColor(msg.isUser ? .white : .primary)
                                        .cornerRadius(16)
                                    if !msg.isUser { Spacer() }
                                }
                                .id(msg.id)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }

                if isLoading {
                    ProgressView("soneAi печатает...")
                        .padding(.vertical, 4)
                }

                HStack(spacing: 8) {
                    TextField("Напишите сообщение...", text: $inputText, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...4)

                    Button(action: sendMessage) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 32))
                    }
                    .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
                }
                .padding()
            }
            .navigationTitle("soneAi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button(action: { showSettings = true }) {
                    Image(systemName: "gearshape")
                }
            }
            .sheet(isPresented: $showSettings) {
                NavigationStack {
                    Form {
                        Section("Настройки Qwen API") {
                            SecureField("API Key (sk-...)", text: $apiKey)
                            TextField("Endpoint URL", text: $baseURL)
                            TextField("Модель (qwen-plus, qwen-max, qwen-turbo)", text: $modelName)
                        }
                        Section("Подсказка") {
                            Text("Для OpenRouter укажите URL:\nhttps://openrouter.ai модель: qwen/qwen-2.5-72b-instruct")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .navigationTitle("Настройки soneAi")
                    .toolbar {
                        Button("Готово") { showSettings = false }
                    }
                }
            }
        }
    }

    func sendMessage() {
        let userText = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userText.isEmpty else { return }
        messages.append(Message(text: userText, isUser: true))
        inputText = ""
        isLoading = true

        Task {
            let reply = await fetchQwenResponse(prompt: userText)
            await MainActor.run {
                messages.append(Message(text: reply, isUser: false))
                isLoading = false
            }
        }
    }

    func fetchQwenResponse(prompt: String) async -> String {
        guard !apiKey.isEmpty, let url = URL(string: baseURL) else {
            return "Ошибка: укажите API-ключ и URL в настройках (⚙️)."
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": modelName,
            "messages": [
                ["role": "system", "content": "Ты — soneAi, умный ИИ-помощник на базе Qwen."],
                ["role": "user", "content": prompt]
            ]
        ]

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, _) = try await URLSession.shared.data(for: request)
            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let first = choices.first,
               let message = first["message"] as? [String: Any],
               let content = message["content"] as? String {
                return content
            }
            return "Ошибка ответа API: \(String(data: data, encoding: .utf8) ?? "")"
        } catch {
            return "Ошибка сети: \(error.localizedDescription)"
        }
    }
}
