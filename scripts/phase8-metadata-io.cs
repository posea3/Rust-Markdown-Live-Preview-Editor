using System;
using System.Collections.Concurrent;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace Phase8Metadata
{
    // Raw bytes are written before UTF-8 line decoding. Control parsing may
    // stop without stopping the drain, and neither queue nor raw output grows
    // without a bound.
    public sealed class OutputPump : IDisposable
    {
        private readonly FileStream raw;
        private readonly Tee tee;
        private readonly BlockingCollection<string> lines;
        private readonly Task task;
        private int discard;
        private string error = "";
        public OutputPump(Stream source, string path, long maximumBytes, int queueCapacity)
        {
            if (maximumBytes < 1 || queueCapacity < 1) throw new ArgumentOutOfRangeException();
            raw = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.Read, 4096, FileOptions.Asynchronous);
            tee = new Tee(source, raw, maximumBytes);
            lines = new BlockingCollection<string>(queueCapacity);
            task = Task.Run(Pump);
        }
        private async Task Pump()
        {
            try
            {
                using (var reader = new StreamReader(tee, new UTF8Encoding(false, true), false, 4096, true))
                {
                    string line;
                    while ((line = await reader.ReadLineAsync().ConfigureAwait(false)) != null)
                    {
                        while (Volatile.Read(ref discard) == 0 && !lines.TryAdd(line, 20)) { }
                    }
                }
            }
            catch (DecoderFallbackException ex)
            {
                Volatile.Write(ref error, ex.GetType().Name + ": " + ex.Message);
                StopQueuing();
                // The reader may have saved only its first buffer. A decoder
                // failure invalidates control text, not the remaining raw pipe.
                var buffer = new byte[4096];
                try
                {
                    while (await tee.ReadAsync(buffer, 0, buffer.Length, CancellationToken.None).ConfigureAwait(false) != 0) { }
                }
                catch (Exception drain) { Volatile.Write(ref error, Error + "; raw drain: " + drain.Message); }
            }
            catch (Exception ex) { Volatile.Write(ref error, ex.GetType().Name + ": " + ex.Message); }
            finally
            {
                try { await raw.FlushAsync().ConfigureAwait(false); }
                catch (Exception ex) { Volatile.Write(ref error, Error + "; raw flush: " + ex.Message); }
                lines.CompleteAdding();
            }
        }
        public bool TryLine(int milliseconds, out string line) { return lines.TryTake(out line, milliseconds); }
        public void StopQueuing()
        {
            Volatile.Write(ref discard, 1);
            string ignored;
            while (lines.TryTake(out ignored)) { }
        }
        public bool Completed { get { return task.IsCompleted; } }
        public bool RawComplete { get { return task.IsCompleted && tee.Eof && !tee.Truncated; } }
        public bool Drained { get { return task.IsCompleted && tee.Eof && Error.Length == 0; } }
        public string Error { get { return Volatile.Read(ref error); } }
        public bool Truncated { get { return tee.Truncated; } }
        public long CapturedBytes { get { return tee.CapturedBytes; } }
        public bool Wait(int milliseconds) { return task.Wait(milliseconds); }
        public void Dispose()
        {
            StopQueuing();
            if (!task.IsCompleted) throw new InvalidOperationException("raw pump is still running");
            raw.Dispose();
            lines.Dispose();
        }
        private sealed class Tee : Stream
        {
            private readonly Stream source, sink;
            private readonly long limit;
            private long count;
            public bool Eof { get; private set; }
            public bool Truncated { get; private set; }
            public long CapturedBytes { get { return Interlocked.Read(ref count); } }
            public Tee(Stream source, Stream sink, long limit) { this.source = source; this.sink = sink; this.limit = limit; }
            private int Allowed(int length) { return (int)Math.Min(length, limit - CapturedBytes); }
            private void Account(int captured, int received)
            {
                Interlocked.Add(ref count, captured);
                if (captured != received) { Truncated = true; throw new IOException("stdout exceeds raw byte limit"); }
                if (received == 0) Eof = true;
            }
            public override int Read(byte[] buffer, int offset, int length)
            {
                int n = source.Read(buffer, offset, length), allowed = Allowed(n);
                if (allowed != 0) sink.Write(buffer, offset, allowed);
                Account(allowed, n);
                return n;
            }
            public override async Task<int> ReadAsync(byte[] buffer, int offset, int length, CancellationToken token)
            {
                int n = await source.ReadAsync(buffer, offset, length, token).ConfigureAwait(false), allowed = Allowed(n);
                if (allowed != 0) await sink.WriteAsync(buffer, offset, allowed, token).ConfigureAwait(false);
                Account(allowed, n);
                return n;
            }
            public override async ValueTask<int> ReadAsync(Memory<byte> buffer, CancellationToken token = default(CancellationToken))
            {
                int n = await source.ReadAsync(buffer, token).ConfigureAwait(false), allowed = Allowed(n);
                if (allowed != 0) await sink.WriteAsync(buffer.Slice(0, allowed), token).ConfigureAwait(false);
                Account(allowed, n);
                return n;
            }
            public override bool CanRead { get { return true; } }
            public override bool CanSeek { get { return false; } }
            public override bool CanWrite { get { return false; } }
            public override long Length { get { throw new NotSupportedException(); } }
            public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
            public override void Flush() { }
            public override long Seek(long offset, SeekOrigin origin) { throw new NotSupportedException(); }
            public override void SetLength(long value) { throw new NotSupportedException(); }
            public override void Write(byte[] buffer, int offset, int length) { throw new NotSupportedException(); }
        }
    }
}
