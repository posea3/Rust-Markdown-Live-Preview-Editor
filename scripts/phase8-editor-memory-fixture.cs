using System;
using System.Text;

public sealed class Phase8EditorMemoryFixture {
    public int source_bytes;
    public string source_digest;
    public string edit_digest;
    public static ulong Digest(string text) {
        ulong hash = 14695981039346656037UL;
        foreach (byte b in Encoding.UTF8.GetBytes(text)) hash = unchecked((hash ^ b) * 1099511628211UL);
        return hash;
    }
    public static Phase8EditorMemoryFixture Get(string name) {
        int bytes;
        switch (name) { case "mixed-10kb": bytes=10000; break; case "mixed-100kb": bytes=100000; break; case "mixed-1mb": bytes=1000000; break; default: throw new Exception("Native fixture is unknown"); }
        const string stanza = "# Profiling heading\r\n\r\nPlain **bold** and *emphasis* with 한글🙂 [[note]].\r\n\r\n- [ ] task\r\n- item\r\n\r\n> [!note] Title\r\n> body **text**\r\n\r\n| A | B |\r\n| - | - |\r\n| 1 | 2 |\r\n\r\n$$\r\nx^2 + y^2\r\n$$\r\n\r\n```rust\r\nlet n = 42;\r\n```\r\n\r\n---\r\n\r\n";
        int width = Encoding.UTF8.GetByteCount(stanza);
        var source = new StringBuilder();
        for (int n=0; n<bytes/width; n++) source.Append(stanza);
        source.Append(' ', bytes%width);
        string text = source.ToString();
        return new Phase8EditorMemoryFixture { source_bytes=bytes, source_digest=Digest(text).ToString(System.Globalization.CultureInfo.InvariantCulture), edit_digest=Digest("x"+text).ToString(System.Globalization.CultureInfo.InvariantCulture) };
    }
}
