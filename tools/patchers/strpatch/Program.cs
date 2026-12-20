using System;
using System.IO;
using System.Text.RegularExpressions;
using dnlib.DotNet;
using dnlib.DotNet.Emit;

internal static class Program
{
    private static readonly Regex ServerListRegex = new Regex(
        @"^https?://[^/\s]+/serverlist/v2/\d+/serverlist\.json(?:\?.*)?$",
        RegexOptions.Compiled | RegexOptions.IgnoreCase);

    private static readonly Regex SdkLoginRegex = new Regex(
        @"^https?://[^/\s]+/sdk/login(?:\?.*)?$",
        RegexOptions.Compiled | RegexOptions.IgnoreCase);

    private static int Main(string[] args)
    {
        if (args.Length == 0)
        {
            Console.Error.WriteLine(
                "Usage: strpatch <assembly.dll> [--server-url <http://host:port>] [--big-area <id>] [--pubkey <gate-key.pem>] [--dry-run]");
            return 2;
        }

        string dllPath = args[0];
        string serverUrl = null;
        string bigArea = "168";
        string pubkeyPath = null;
        bool dryRun = false;

        for (int i = 1; i < args.Length; i++)
        {
            if (args[i] == "--server-url" && i + 1 < args.Length)
                serverUrl = args[++i].TrimEnd('/');
            else if (args[i] == "--big-area" && i + 1 < args.Length)
                bigArea = args[++i];
            else if (args[i] == "--pubkey" && i + 1 < args.Length)
                pubkeyPath = args[++i];
            else if (args[i] == "--dry-run")
                dryRun = true;
            else if (args[i].EndsWith(".pem", StringComparison.OrdinalIgnoreCase) && pubkeyPath == null)
                pubkeyPath = args[i];
            else
            {
                Console.Error.WriteLine($"Unknown argument: {args[i]}");
                return 2;
            }
        }

        string pubkeyPem = null;
        if (!string.IsNullOrEmpty(pubkeyPath))
        {
            pubkeyPem = File.ReadAllText(pubkeyPath).Replace("\r\n", "\n").Trim();
            if (!pubkeyPem.Contains("BEGIN RSA PUBLIC KEY"))
            {
                Console.Error.WriteLine($"Invalid RSA public key PEM: {pubkeyPath}");
                return 2;
            }
        }

        int changed = 0;
        int matched = 0;
        string targetServerList = serverUrl != null ? $"{serverUrl}/serverlist/v2/{bigArea}/serverlist.json" : null;
        string targetSdkLogin = serverUrl != null ? $"{serverUrl}/sdk/login" : null;

        byte[] raw = File.ReadAllBytes(dllPath);
        using var ms = new MemoryStream(raw, writable: false);
        using var mod = ModuleDefMD.Load(ms);

        foreach (var type in mod.GetTypes())
        {
            foreach (var method in type.Methods)
            {
                if (!method.HasBody) continue;
                foreach (var ins in method.Body.Instructions)
                {
                    if (ins.OpCode != OpCodes.Ldstr || ins.Operand is not string s) continue;
                    string replacement = s;

                    if (pubkeyPem != null && s.Contains("BEGIN RSA PUBLIC KEY"))
                    {
                        matched++;
                        replacement = pubkeyPem;
                    }
                    else if (targetServerList != null && ServerListRegex.IsMatch(s))
                    {
                        matched++;
                        replacement = targetServerList;
                    }
                    else if (targetSdkLogin != null && SdkLoginRegex.IsMatch(s))
                    {
                        matched++;
                        replacement = targetSdkLogin;
                    }

                    if (!string.Equals(replacement, s, StringComparison.Ordinal))
                    {
                        ins.Operand = replacement;
                        changed++;
                        string previewOld = s.Length > 96 ? s.Substring(0, 96) + "..." : s;
                        string previewNew = replacement.Length > 96 ? replacement.Substring(0, 96) + "..." : replacement;
                        Console.WriteLine($"patched {Path.GetFileName(dllPath)} {type.FullName}::{method.Name}: {previewOld} -> {previewNew}");
                    }
                }
            }
        }

        Console.WriteLine($"{Path.GetFileName(dllPath)}: matched={matched} changed={changed} dry_run={dryRun}");
        if (!dryRun && changed > 0)
        {
            string tmp = dllPath + ".tmp";
            mod.Write(tmp);
            File.Move(tmp, dllPath, overwrite: true);
        }
        return 0;
    }
}
