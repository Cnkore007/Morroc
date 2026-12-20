using System;
using System.IO;
using UnityEditor;
using UnityEngine;

public static class ClientBuild
{
    public static void BuildMac()
    {
        var scenes = new[]
        {
            "Assets/Scenes/HybridCLRLauncher.unity",
            "Assets/Scenes/GameMainLancher.unity",
            "Assets/Scenes/Launcher.unity",
        };
        var productName = Environment.GetEnvironmentVariable("RO3_PRODUCT_NAME");
        if (string.IsNullOrEmpty(productName))
            productName = "Morroc";

        var outPath = Environment.GetEnvironmentVariable("RO3_OUT_APP");
        if (string.IsNullOrEmpty(outPath))
            throw new InvalidOperationException("RO3_OUT_APP environment variable is required");

        var outDir = Path.GetDirectoryName(outPath);
        if (!string.IsNullOrEmpty(outDir))
            Directory.CreateDirectory(outDir);

        PlayerSettings.productName = productName;
        PlayerSettings.SetScriptingBackend(BuildTargetGroup.Standalone, ScriptingImplementation.Mono2x);

        var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions
        {
            scenes = scenes,
            locationPathName = outPath,
            target = BuildTarget.StandaloneOSX,
            options = BuildOptions.None,
        });

        Debug.Log("[morroc] build result: " + report.summary.result
            + " errors=" + report.summary.totalErrors
            + " size=" + report.summary.totalSize
            + " out=" + outPath);

        EditorApplication.Exit(report.summary.totalErrors == 0 ? 0 : 1);
    }
}
