import Foundation

/// The transcription/cleanup styles the user can pick. Each mode maps to a
/// system-style instruction that is sent to Gemini together with the audio.
enum PromptMode: String, CaseIterable, Identifiable, Codable {
    case cleanDictation
    case rawTranscript
    case professionalEmail
    case bulletNotes
    case chatPrompt
    case rewriteClearly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cleanDictation: return "Clean Dictation"
        case .rawTranscript: return "Raw Transcript"
        case .professionalEmail: return "Professional Email"
        case .bulletNotes: return "Bullet Notes"
        case .chatPrompt: return "Chat Prompt"
        case .rewriteClearly: return "Rewrite Clearly"
        }
    }

    var symbolName: String {
        switch self {
        case .cleanDictation: return "text.badge.checkmark"
        case .rawTranscript: return "waveform"
        case .professionalEmail: return "envelope"
        case .bulletNotes: return "list.bullet"
        case .chatPrompt: return "bubble.left.and.bubble.right"
        case .rewriteClearly: return "wand.and.stars"
        }
    }

    /// The base instruction for this mode, before any language hint.
    private var baseInstruction: String {
        switch self {
        case .cleanDictation:
            return """
            Transcribe the provided audio accurately. Correct grammar and punctuation. \
            Remove filler words, repeated false starts, and obvious speech disfluencies. \
            Preserve the speaker's meaning, tone, and wording as much as possible. \
            Do not add new ideas. Return only the final cleaned text, with no commentary.
            """
        case .rawTranscript:
            return """
            Transcribe the provided audio verbatim. Keep every word exactly as spoken, \
            including filler words and false starts. Only add basic punctuation and \
            capitalization for readability. Do not rephrase, summarize, or add commentary. \
            Return only the transcript.
            """
        case .professionalEmail:
            return """
            Transcribe the provided audio, then rewrite it as a clear, polite, professional email. \
            Fix grammar and punctuation, remove filler words and false starts, and organize the \
            content into well-formed paragraphs. Preserve the speaker's intent and key points. \
            Do not invent facts. Return only the email body text, with no subject line and no commentary.
            """
        case .bulletNotes:
            return """
            Transcribe the provided audio, then convert it into concise, well-structured bullet notes. \
            Group related points, remove filler and repetition, and keep each bullet short and clear. \
            Preserve all key information and intent. Do not add new ideas. \
            Return only the bullet list, with no commentary.
            """
        case .chatPrompt:
            return """
            Transcribe the provided audio and turn it into a clear, well-structured prompt suitable \
            for sending to an AI chat assistant. Fix grammar, remove filler and false starts, and \
            make the request explicit and unambiguous while preserving the speaker's intent. \
            Do not answer the request. Return only the rewritten prompt, with no commentary.
            """
        case .rewriteClearly:
            return """
            Transcribe the provided audio, then rewrite it to be clear, concise, and easy to read. \
            Fix grammar and punctuation, remove filler words, false starts, and redundancy, and \
            improve flow while fully preserving the original meaning and tone. Do not add new ideas. \
            Return only the rewritten text, with no commentary.
            """
        }
    }

    /// Builds the full instruction, optionally adding a language hint.
    /// - Parameter language: A language preference. Use `nil` or "Auto" to let Gemini detect it.
    func instruction(language: String?) -> String {
        var instruction = baseInstruction
        if let language, !language.isEmpty, language.caseInsensitiveCompare("Auto") != .orderedSame {
            instruction += "\n\nThe audio is primarily in \(language). Produce the output in \(language)."
        }
        return instruction
    }
}
