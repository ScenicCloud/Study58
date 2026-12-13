using System.Net.Http.Headers;
using System.Security.Cryptography;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.IO.Compression;

namespace Study58;

public record ReleaseFile(Version Version, string Name, string Hash, long Size)
{
    public const string Repository = "https://github.com/ScenicCloud/Study58";
    public const string Endpoint = "https://api.github.com/repos/ScenicCloud/Study58/releases/latest";
    public string Page => Repository + "/releases/tag/v" + Version;
    public string Url => Repository + "/releases/download/v" + Version + "/" + Name;
    static readonly HttpClient Client = new(new HttpClientHandler { UseCookies = false, MaxAutomaticRedirections = 4 })
    {
        Timeout = TimeSpan.FromMinutes(10),
        MaxResponseContentBufferSize = 2 * 1024 * 1024,
        DefaultRequestHeaders = { UserAgent = { new ProductInfoHeaderValue("Study58", "1") } }
    };

    public static ReleaseFile? Parse(string json, Version current, bool portable)
    {
        using var doc = JsonDocument.Parse(json);
        var release = doc.RootElement;
        if (release.GetProperty("draft").GetBoolean() || release.GetProperty("prerelease").GetBoolean()) return null;
        var tag = release.GetProperty("tag_name").GetString() ?? "";
        if (!Regex.IsMatch(tag, @"\Av[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}\z") ||
            !Version.TryParse(tag[1..], out var version) || "v" + version != tag)
            throw new InvalidDataException("正式版标签需要使用 v主版本.次版本.修订号");
        if (version <= current) return null;
        string name = $"Study58-{version}-Windows-x64-" + (portable ? "Portable.zip" : "Setup.exe");
        foreach (var file in release.GetProperty("assets").EnumerateArray())
        {
            if (file.GetProperty("name").GetString() != name || file.GetProperty("state").GetString() != "uploaded") continue;
            string hash = file.TryGetProperty("digest", out var field) ? field.GetString() ?? "" : "";
            long size = file.GetProperty("size").GetInt64();
            if (!Regex.IsMatch(hash, @"\Asha256:[0-9a-fA-F]{64}\z") || size is <= 0 or > 536870912)
                throw new InvalidDataException("无法验证此版本的安装包，请查看发布页");
            return new(version, name, hash[7..], size);
        }
        throw new InvalidDataException("新版本暂缺匹配的 Windows x64 更新包");
    }

    public static async Task<ReleaseFile?> Check(Version current, bool portable)
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(20));
        return Parse(await Client.GetStringAsync(Endpoint, timeout.Token), current, portable);
    }
    public async Task Download(string path, IProgress<int> progress, CancellationToken cancel)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        timeout.CancelAfter(TimeSpan.FromMinutes(12));
        using var response = await Client.GetAsync(Url, HttpCompletionOption.ResponseHeadersRead, timeout.Token);
        response.EnsureSuccessStatusCode();
        using var input = await response.Content.ReadAsStreamAsync(timeout.Token);
        using var output = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None, 131072, true);
        await VerifyAndCopy(input, output, progress, timeout.Token);
    }
    public async Task VerifyAndCopy(Stream input, Stream output, IProgress<int> progress, CancellationToken cancel)
    {
        using var hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        byte[] buffer = new byte[131072];
        long total = 0;
        int last = -1;
        while (await input.ReadAsync(buffer, cancel) is int count && count > 0)
        {
            total += count;
            if (total > Size) throw new InvalidDataException("更新文件过大，已取消安装");
            hash.AppendData(buffer, 0, count);
            await output.WriteAsync(buffer.AsMemory(0, count), cancel);
            int percent = (int)(100 * total / Size);
            if (percent != last) progress.Report(last = percent);
        }
        if (total != Size || !Convert.ToHexString(hash.GetHashAndReset()).Equals(Hash, StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException("更新包 SHA-256 校验失败，已取消安装");
    }
}

public static class PortableUpdate
{
    public static void Extract(string archive, string output)
    {
        using var zip = ZipFile.OpenRead(archive);
        long total = 0;
        foreach (var entry in zip.Entries)
        {
            var parts = entry.FullName.Split('/');
            if (parts.Length < 2 || parts[0] != "Study58" || parts.Any(x => x.Length == 0 || x is "." or ".." || x.Contains(':') || x.Contains('\\')) ||
                entry.Length > 1073741824 || (total += entry.Length) > 1073741824 || entry.FullName.EndsWith("Uninstall.exe", StringComparison.OrdinalIgnoreCase))
                throw new InvalidDataException("免安装包目录结构异常");
            string path = Path.Combine(output, Path.Combine(parts[1..]));
            Directory.CreateDirectory(Path.GetDirectoryName(path)!);
            entry.ExtractToFile(path);
        }
        foreach (var file in new[] { "Study58.exe", "Study58.dll", "Study58.runtimeconfig.json", "Core.dll" })
            if (!File.Exists(Path.Combine(output, file))) throw new InvalidDataException("免安装包不完整");
    }

    // Move only packaged files. Other files in the user's portable directory stay untouched.
    public static void Replace(string source, string target, string backup, Action launch)
    {
        var changed = new Stack<(string file, string? old)>();
        try
        {
            foreach (var next in Directory.GetFiles(source, "*", SearchOption.AllDirectories))
            {
                string rel = Path.GetRelativePath(source, next);
                string file = Path.Combine(target, rel);
                string? old = null;
                for (var dir = new DirectoryInfo(Path.GetDirectoryName(file)!); dir != null && dir.FullName != target; dir = dir.Parent)
                    if (dir.Exists && dir.Attributes.HasFlag(FileAttributes.ReparsePoint))
                        throw new IOException("目标目录包含重定向路径");
                Directory.CreateDirectory(Path.GetDirectoryName(file)!);
                if (File.Exists(file))
                {
                    old = Path.Combine(backup, rel);
                    Directory.CreateDirectory(Path.GetDirectoryName(old)!);
                    File.Move(file, old);
                }
                changed.Push((file, old));
                File.Copy(next, file);
            }
            launch();
        }
        catch
        {
            while (changed.TryPop(out var pair))
            {
                if (pair.old != null) File.Move(pair.old, pair.file, true);
                else File.Delete(pair.file);
            }
            throw;
        }
    }
}
