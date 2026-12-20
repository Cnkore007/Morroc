using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using dnlib.DotNet;
using dnlib.DotNet.Emit;

internal static class Program
{
    // Mapping from Obf_H.Obf_pC<T> abstract property accessors to their concrete helper methods
    // (Obfuz renamed properties with a different offset on subclasses than on the generic base).
    private static readonly (string PropAccessor, string TargetMethod, bool IsSetter)[] DynamicAtlasMap =
    {
        ("get_Obf_C", "Obf_ycD", false),
        ("get_Obf_d", "Obf_YcD", false),
        ("set_Obf_d", "Obf_zcD", true),
        ("get_Obf_D", "Obf_ZcD", false),
        ("set_Obf_D", "Obf_aCD", true),
        ("get_Obf_e", "Obf_ACD", false),
        ("set_Obf_e", "Obf_bCD", true),
    };

    private static bool InheritsFrom(TypeDef type, string baseFullName)
    {
        var bt = type.BaseType;
        while (bt != null)
        {
            string fn = bt is TypeSpec ts && ts.TypeSig is GenericInstSig gis
                ? gis.GenericType.FullName
                : bt.FullName;
            if (fn == baseFullName)
                return true;
            var td = bt.ResolveTypeDef();
            if (td == null)
                break;
            bt = td.BaseType;
        }
        return false;
    }

    private static MethodDef FindMethod(TypeDef type, string name, int paramCount)
    {
        var cur = type;
        while (cur != null)
        {
            var m = cur.Methods.FirstOrDefault(x =>
                x.Name == name &&
                !x.IsStatic &&
                x.Parameters.Count == 1 + paramCount);
            if (m != null)
                return m;
            cur = cur.BaseType?.ResolveTypeDef();
        }
        return null;
    }

    private static int FixHlPlugins(ModuleDefMD mod)
    {
        int added = 0;
        const string baseName = "Obf_LA.Obf_iK`1";
        var baseType = mod.Find(baseName, isReflectionName: true);
        if (baseType == null)
            return 0;

        foreach (var type in mod.GetTypes())
        {
            if (type.IsAbstract || type.IsInterface)
                continue;
            if (!InheritsFrom(type, baseName))
                continue;

            bool hasObfA = type.Methods.Any(m => m.Name == "get_Obf_a" && !m.IsStatic && m.Parameters.Count == 1);
            var getInfo = type.Methods.FirstOrDefault(m => m.Name == "get_Info" && !m.IsStatic && m.Parameters.Count == 1);
            if (hasObfA || getInfo == null)
                continue;

            var attrs = MethodAttributes.Public | MethodAttributes.HideBySig |
                        MethodAttributes.SpecialName | MethodAttributes.Virtual;
            var sig = MethodSig.CreateInstance(getInfo.ReturnType);
            var fwd = new MethodDefUser("get_Obf_a", sig, attrs);
            var body = new CilBody();
            body.Instructions.Add(Instruction.Create(OpCodes.Ldarg_0));
            body.Instructions.Add(Instruction.Create(OpCodes.Callvirt, getInfo));
            body.Instructions.Add(Instruction.Create(OpCodes.Ret));
            fwd.Body = body;
            type.Methods.Add(fwd);

            added++;
            Console.WriteLine($"vtablefix HL: added {type.FullName}::get_Obf_a -> get_Info");
        }
        return added;
    }

    private static readonly (string IfaceAccessor, string TargetMethod, bool IsSetter)[] ObfWcExplicitMap =
    {
        ("get_Obf_a", "Obf_ycD", false),
        ("get_Obf_A", "Obf_HCD", false),
        ("get_Obf_b", "Obf_fCD", false),
        ("get_Obf_B", "Obf_FCD", false),
        ("get_Obf_c", "Obf_gCD", false),
        ("get_Obf_C", "Obf_GCD", false),
        ("set_Obf_C", "Obf_hCD", true),
        ("get_Obf_d", "Obf_YcD", false),
        ("set_Obf_d", "Obf_zcD", true),
        ("get_Obf_D", "Obf_ZcD", false),
        ("set_Obf_D", "Obf_aCD", true),
        ("get_Obf_e", "Obf_ACD", false),
        ("set_Obf_e", "Obf_bCD", true),
        ("get_Obf_E", "Obf_iCD", false),
        ("set_Obf_E", "Obf_ICD", true),
    };

    private static int FixDynamicAtlasSubclasses(ModuleDefMD mod)
    {
        int added = 0;
        const string baseName = "Obf_H.Obf_pC`1";
        var baseType = mod.Find(baseName, isReflectionName: true);
        var ifaceType = mod.Find("Obf_H.Obf_WC", isReflectionName: true);
        if (baseType == null)
            return 0;

        // Add explicit interface implementations for Obf_WC property accessors directly on Obf_pC<T>
        // so renamed property collisions (e.g. Obf_WC::get_Obf_A returning string vs Obf_pC::get_Obf_A returning Texture)
        // satisfy Mono's strict vtable verifier without disturbing existing callers.
        if (ifaceType != null)
        {
            var genParam = new GenericVar(0, baseType);
            var openBase = new GenericInstSig(new ClassSig(baseType), genParam);
            var openBaseSpec = new TypeSpecUser(openBase);
            foreach (var (ifaceAccessor, targetName, isSetter) in ObfWcExplicitMap)
            {
                string explicitName = $"Obf_H.Obf_WC.{ifaceAccessor}";
                if (baseType.Methods.Any(m => m.Name == explicitName))
                    continue;
                int pCount = isSetter ? 1 : 0;
                var ifaceMethod = ifaceType.Methods.FirstOrDefault(m =>
                    m.Name == ifaceAccessor && !m.IsStatic && m.Parameters.Count == 1 + pCount);
                var target = baseType.Methods.FirstOrDefault(m =>
                    m.Name == targetName && !m.IsStatic && m.Parameters.Count == 1 + pCount);
                if (ifaceMethod == null || target == null)
                {
                    Console.WriteLine($"vtablefix WARN: Obf_pC/Obf_WC missing {ifaceAccessor} or {targetName}");
                    continue;
                }

                var attrs = MethodAttributes.Private | MethodAttributes.Final | MethodAttributes.HideBySig |
                            MethodAttributes.NewSlot | MethodAttributes.SpecialName | MethodAttributes.Virtual;
                var sig = isSetter
                    ? MethodSig.CreateInstance(ifaceMethod.ReturnType, ifaceMethod.MethodSig.Params.ToArray())
                    : MethodSig.CreateInstance(ifaceMethod.ReturnType);
                var impl = new MethodDefUser(explicitName, sig, attrs);
                impl.Overrides.Add(new MethodOverride(impl, ifaceMethod));

                var targetRef = new MemberRefUser(mod, target.Name, target.MethodSig, openBaseSpec);
                var body = new CilBody();
                body.Instructions.Add(Instruction.Create(OpCodes.Ldarg_0));
                if (isSetter)
                    body.Instructions.Add(Instruction.Create(OpCodes.Ldarg_1));
                body.Instructions.Add(Instruction.Create(OpCodes.Callvirt, targetRef));
                body.Instructions.Add(Instruction.Create(OpCodes.Ret));
                impl.Body = body;
                baseType.Methods.Add(impl);
                added++;
                Console.WriteLine($"vtablefix Atlas: added explicit {baseType.FullName}::{explicitName} -> {target.Name}");
            }
        }

        foreach (var type in mod.GetTypes())
        {
            if (type.IsAbstract || type.IsInterface)
                continue;
            if (!InheritsFrom(type, baseName))
                continue;

            // Obfuz emitted non-NewSlot virtual accessors on subclasses whose names collide with
            // sealed (final) virtual accessors on Obf_pC<T> (e.g. get_Obf_A: int vs Texture).
            foreach (var m in type.Methods)
            {
                if (!m.IsVirtual || m.IsNewSlot || m.IsStatic)
                    continue;
                var baseMatch = baseType.Methods.FirstOrDefault(bm =>
                    bm.Name == m.Name && !bm.IsStatic && bm.IsVirtual);
                if (baseMatch != null && baseMatch.IsFinal)
                {
                    m.Attributes |= MethodAttributes.NewSlot;
                    added++;
                    Console.WriteLine($"vtablefix Atlas: marked NewSlot on {type.FullName}::{m.Name} (avoids sealed base collision)");
                }
            }

            foreach (var (accessorName, targetName, isSetter) in DynamicAtlasMap)
            {
                int pCount = isSetter ? 1 : 0;
                bool exists = type.Methods.Any(m => m.Name == accessorName && !m.IsStatic && m.Parameters.Count == 1 + pCount);
                if (exists)
                    continue;

                var target = FindMethod(type, targetName, pCount);
                if (target == null)
                {
                    Console.WriteLine($"vtablefix WARN: {type.FullName} missing target {targetName} for {accessorName}");
                    continue;
                }

                // Prefer matching the base abstract method signature directly when available.
                var baseMethod = baseType.Methods.FirstOrDefault(m =>
                    m.Name == accessorName && !m.IsStatic && m.Parameters.Count == 1 + pCount);
                var retType = baseMethod != null ? baseMethod.ReturnType : target.ReturnType;
                var argTypes = baseMethod != null
                    ? baseMethod.MethodSig.Params.ToArray()
                    : target.MethodSig.Params.ToArray();

                var attrs = MethodAttributes.Public | MethodAttributes.HideBySig |
                            MethodAttributes.SpecialName | MethodAttributes.Virtual;
                var sig = isSetter
                    ? MethodSig.CreateInstance(retType, argTypes)
                    : MethodSig.CreateInstance(retType);
                var fwd = new MethodDefUser(accessorName, sig, attrs);
                var body = new CilBody();
                body.Instructions.Add(Instruction.Create(OpCodes.Ldarg_0));
                if (isSetter)
                    body.Instructions.Add(Instruction.Create(OpCodes.Ldarg_1));
                body.Instructions.Add(Instruction.Create(OpCodes.Callvirt, target));
                body.Instructions.Add(Instruction.Create(OpCodes.Ret));
                fwd.Body = body;
                type.Methods.Add(fwd);

                added++;
                Console.WriteLine($"vtablefix Atlas: added {type.FullName}::{accessorName} -> {target.DeclaringType.Name}::{target.Name}");
            }
        }
        return added;
    }

    private static int FixWorldStreamPlatform(ModuleDefMD mod)
    {
        var type = mod.Find("HappyEngine.WorldStream.WorldStreamTool.TerrainLightmapInfo", isReflectionName: true);
        if (type == null)
            return 0;
        var method = type.Methods.FirstOrDefault(m => m.Name == "GetHeader" && m.HasBody);
        if (method == null)
            return 0;
        int patched = 0;
        foreach (var ins in method.Body.Instructions)
        {
            if (ins.OpCode == OpCodes.Ldc_I4_M1)
            {
                ins.OpCode = OpCodes.Ldc_I4_0;
                patched++;
                Console.WriteLine("vtablefix WorldStream: patched TerrainLightmapInfo::GetHeader default index -1 -> 0 (OSXPlayer)");
            }
        }
        return patched;
    }

    private static int AddExplicitOverride(
        ModuleDefMD mod,
        string typeFullName,
        string ifaceFullName,
        string ifaceMethodName,
        string targetMethodName,
        string explicitName)
    {
        var type = mod.Find(typeFullName, isReflectionName: true);
        var iface = mod.Find(ifaceFullName, isReflectionName: true);
        if (type == null || iface == null)
            return 0;
        var im = iface.Methods.FirstOrDefault(m => m.Name == ifaceMethodName && m.Parameters.Count == 1);
        var target = type.Methods.FirstOrDefault(m => m.Name == targetMethodName && !m.IsStatic && m.Parameters.Count == 1);
        if (im == null || target == null)
            return 0;
        bool already = type.Methods.Any(m => m.Overrides.Any(ov =>
            ov.MethodDeclaration.Name == im.Name &&
            ov.MethodDeclaration.DeclaringType.FullName == iface.FullName));
        if (already)
            return 0;

        var attrs = MethodAttributes.Private | MethodAttributes.Final | MethodAttributes.HideBySig |
                    MethodAttributes.SpecialName | MethodAttributes.NewSlot | MethodAttributes.Virtual;
        var fwd = new MethodDefUser(explicitName, MethodSig.CreateInstance(im.ReturnType), attrs);
        var body = new CilBody();
        body.Instructions.Add(Instruction.Create(OpCodes.Ldarg_0));
        body.Instructions.Add(Instruction.Create(target.IsVirtual ? OpCodes.Callvirt : OpCodes.Call, target));
        body.Instructions.Add(Instruction.Create(OpCodes.Ret));
        fwd.Body = body;
        fwd.Overrides.Add(new MethodOverride(fwd, im));
        type.Methods.Add(fwd);

        Console.WriteLine($"vtablefix Explicit: added {typeFullName}::{explicitName} -> {targetMethodName} (overrides {ifaceFullName}::{ifaceMethodName})");
        return 1;
    }

    private static int FixObfuzInterfaceSlots(ModuleDefMD mod)
    {
        int added = 0;
        // Obfuz renamed colliding property getters on MonoBehaviours while IL2CPP dispatches by slot.
        // Mono requires explicit overrides matching the interface method name, or instantiation fails.
        added += AddExplicitOverride(mod, "AutoSmoothPosition", "Obf_cB", "get_Obf_a", "Obf_Tu", "Obf_cB.get_Obf_a");
        added += AddExplicitOverride(mod, "SoftMasking.SoftMask", "Obf_M.Obf_xe", "get_Obf_a", "Obf_kgD", "Obf_M.Obf_xe.get_Obf_a");
        added += AddExplicitOverride(mod, "SoftMasking.SoftMask", "Obf_M.Obf_xe", "get_Obf_A", "Obf_hgD", "Obf_M.Obf_xe.get_Obf_A");
        return added;
    }

    private static int Main(string[] args)
    {
        if (args.Length == 0)
        {
            Console.Error.WriteLine("Usage: vtablefix <assembly.dll> [assembly2.dll ...]");
            return 2;
        }

        foreach (var path in args)
        {
            byte[] raw = File.ReadAllBytes(path);
            using var ms = new MemoryStream(raw, writable: false);
            using var mod = ModuleDefMD.Load(ms);

            int fixedCount = 0;
            fixedCount += FixHlPlugins(mod);
            fixedCount += FixDynamicAtlasSubclasses(mod);
            fixedCount += FixObfuzInterfaceSlots(mod);
            fixedCount += FixWorldStreamPlatform(mod);

            Console.WriteLine($"{Path.GetFileName(path)}: vtablefix_added={fixedCount}");
            if (fixedCount > 0)
            {
                string tmp = path + ".tmp";
                mod.Write(tmp);
                File.Move(tmp, path, overwrite: true);
            }
        }
        return 0;
    }
}
