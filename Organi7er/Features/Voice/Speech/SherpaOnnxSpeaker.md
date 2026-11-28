# Piper/Kokoro via sherpa-onnx (Stub, nicht gebaut)

Plan: `final class SherpaSpeaker: Speaker` mit denselben Signaturen wie `AVSpeechSpeaker`.
- Modell (Piper de_DE-thorsten / Kokoro) per Download-Manager nach Application Support laden.
- `speak`: Text → PCM via sherpa-onnx (`SherpaOnnxOfflineTts`) → `AVAudioPlayerNode`/`AVAudioEngine`; Continuation bei Ende.
- `stop()`: Player stoppen, Continuation freigeben.
- `availableVoices`: Speaker-IDs des Modells als `VoiceOption`.
- Füllsatz-Cache (Paket 5): gerenderte WAVs pro Stimme ablegen.
- Lizenzen der Stimmen vorab klären.
