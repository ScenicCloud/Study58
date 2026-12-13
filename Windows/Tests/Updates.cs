using Study58;
using System.IO.Compression;
using System.Security.Cryptography;
using System.Text.Json;

static class UpdateTests
{
    public static async Task Run(bool live)
    {
        string Fixture(string tag, bool draft = false, bool pre = false, string? hash = null) =>
            JsonSerializer.Serialize(new
            {
                tag_name = "v" + tag,
                draft,
                prerelease = pre,
                assets = new[] { "Setup.exe", "Portable.zip" }.Select(f => new
                {
                    name = $"Study58-{tag}-Windows-x64-{f}",
                    state = "uploaded",
                    size = 3,
                    digest = "sha256:" + (hash ?? Convert.ToHexString(SHA256.HashData("abc"u8)))
                })
            });
        static void Assert(bool ok) { if (!ok) throw new Exception("Updater check failed"); }
        Version current = new(2, 4, 0);
        foreach (var j in new[] { Fixture("2.3.0"), Fixture("2.4.0"), Fixture("3.0.0", true), Fixture("3.0.0", false, true) })
            Assert(ReleaseFile.Parse(j, current, false) == null);
        foreach (var j in new[] { Fixture("2.8.0", hash: "bad"), Fixture("2.5.0-beta"), Fixture("3.0.0").Replace("Setup.exe", "Setup.exe.txt") })
        {
            try { ReleaseFile.Parse(j, current, false); throw new Exception("invalid release accepted"); } catch (InvalidDataException) { }
        }
        var file = ReleaseFile.Parse(Fixture("2.10.1"), current, false)!;
        Assert(file.Url.EndsWith("v2.10.1/Study58-2.10.1-Windows-x64-Setup.exe"));
        Assert(ReleaseFile.Parse(Fixture("2.10.1"), current, true)!.Name.EndsWith("Portable.zip"));
        foreach (var input in new[] { "abc", "abd", "ab", "abcd" })
        {
            try { await file.VerifyAndCopy(new MemoryStream(System.Text.Encoding.ASCII.GetBytes(input)), new MemoryStream(), new Progress<int>(), default); Assert(input == "abc"); }
            catch (InvalidDataException) { Assert(input != "abc"); }
        }
        Console.WriteLine("PASS stable version ordering, asset selection, digest and truncation");
        var temp = Directory.CreateTempSubdirectory();
        try
        {
            string old = Path.Join(temp.FullName, "old"), stage = Path.Join(temp.FullName, "stage"), archive = Path.Join(temp.FullName, "app.zip");
            Directory.CreateDirectory(old);
            using (var zip = ZipFile.Open(archive, ZipArchiveMode.Create))
                zip.CreateEntry("Study58/../outside");
            try { PortableUpdate.Extract(archive, stage); Assert(false); } catch (InvalidDataException) { }
            File.Delete(archive);
            using (var zip = ZipFile.Open(archive, ZipArchiveMode.Create))
                foreach (var n in new[] { "Study58.exe", "Study58.dll", "Study58.runtimeconfig.json", "Core.dll", "Data/test.txt" })
                {
                    using var writer = new StreamWriter(zip.CreateEntry("Study58/" + n).Open());
                    writer.Write("next");
                }
            PortableUpdate.Extract(archive, stage);
            var exe = Path.Join(old, "Study58.exe"); var notes = Path.Join(old, "notes.txt");
            File.WriteAllText(exe, "prior"); File.WriteAllText(notes, "keep");
            try { PortableUpdate.Replace(stage, old, Path.Join(temp.FullName, "backup"), () => throw new IOException("test")); Assert(false); } catch (IOException) { }
            Assert(File.ReadAllText(exe) == "prior" && !File.Exists(Path.Join(old, "Core.dll")));
            PortableUpdate.Replace(stage, old, Path.Join(temp.FullName, "ok"), () => { });
            Assert(File.ReadAllText(exe) == "next" && File.ReadAllText(notes) == "keep");
            Console.WriteLine("PASS ZIP containment, portable rollback and successful upgrade");
            if (live)
            {
                foreach (bool portable in new[] { true, false })
                {
                    var item = await ReleaseFile.Check(new Version(0, 0, 0), portable) ?? throw new Exception();
                    string p = Path.Join(temp.FullName, item.Name);
                    await item.Download(p, new Progress<int>(), default);
                    if (portable) PortableUpdate.Extract(p, Path.Join(temp.FullName, "live"));
                    Console.WriteLine("PASS download and verify " + item.Name);
                }
            }
        }
        finally { temp.Delete(true); }
    }
}
