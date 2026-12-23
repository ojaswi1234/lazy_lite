# voice_win_speech.ps1 - Windows built-in offline STT via System.Speech (SAPI)
# Engine lives in inline C# - PowerShell scriptblock event handlers crash the
# SAPI audio thread (exit code 2). C# writes the same JSON-lines protocol.
$src = @'
using System;
using System.IO;
using System.Speech.Recognition;
using System.Threading;

public static class WinSttBridge {
    static SpeechRecognitionEngine rec;
    static void Emit(string json) {
        try { Console.Out.WriteLine(json); Console.Out.Flush(); } catch {}
    }
    static string J(string s) {
        return "\"" + (s ?? "").Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\n", " ").Replace("\r", " ") + "\"";
    }
    public static int Run() {
        try {
            rec = new SpeechRecognitionEngine();
            rec.LoadGrammar(new DictationGrammar());
            rec.SetInputToDefaultAudioDevice();
        } catch (Exception ex) {
            Emit("{\"event\":\"error\",\"code\":\"audio\",\"message\":\"Windows speech init failed: " + J(ex.Message) + "\",\"fatal\":true}");
            return 1;
        }
        rec.SpeechHypothesized += (s, e) => {
            if (e.Result != null && !string.IsNullOrEmpty(e.Result.Text))
                Emit("{\"event\":\"interim\",\"text\":" + J(e.Result.Text) + "}");
        };
        rec.SpeechRecognized += (s, e) => {
            if (e.Result != null && !string.IsNullOrEmpty(e.Result.Text))
                Emit("{\"event\":\"final\",\"text\":" + J(e.Result.Text) + ",\"auto_submit\":true}");
        };
        rec.SpeechDetected += (s, e) => Emit("{\"event\":\"status\",\"state\":\"speaking\"}");
        rec.SpeechRecognitionRejected += (s, e) => Emit("{\"event\":\"status\",\"state\":\"listening\"}");

        Emit("{\"event\":\"ready\",\"backend\":\"win-speech\"}");
        rec.RecognizeAsync(RecognizeMode.Multiple);

        string line;
        while ((line = Console.In.ReadLine()) != null) {
            var c = line.Trim().ToUpperInvariant();
            if (c == "PAUSE" || c == "STOP") {
                try { rec.RecognizeAsyncStop(); } catch {}
                Emit("{\"event\":\"status\",\"state\":\"paused\"}");
            } else if (c == "LISTEN" || c == "START") {
                try { rec.RecognizeAsync(RecognizeMode.Multiple); } catch {}
                Emit("{\"event\":\"status\",\"state\":\"listening\"}");
            } else if (c.Contains("QUIT") || c.Contains("EXIT") || c.Contains("KILL")) {
                break;
            }
        }
        try { rec.Dispose(); } catch {}
        return 0;
    }
}
'@

Add-Type -TypeDefinition $src -ReferencedAssemblies System.Speech
exit [WinSttBridge]::Run()
