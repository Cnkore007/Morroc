using System;
using System.IO;
using System.Linq;
using dnlib.DotNet;
using dnlib.DotNet.Emit;
class P {
  static string[] WinLibs={"kernel32","user32","imm32","shell32","gdi32","winmm","advapi32","ole32","ws2_32"};
  static int Main(string[] args){
    foreach(var path in args){
      int patched=0;
      using var mod=ModuleDefMD.Load(path);
      foreach(var type in mod.GetTypes()){
        foreach(var m in type.Methods){
          if(!m.IsPinvokeImpl || m.ImplMap==null) continue;
          string lib=m.ImplMap.Module.Name.ToLowerInvariant();
          if(!WinLibs.Any(w=>lib.StartsWith(w))) continue;
          m.IsPinvokeImpl=false;
          m.ImplMap=null;
          var body=new CilBody();
          var rt=m.ReturnType;
          if(rt.FullName=="System.Void"){}
          else if(rt.IsValueType && !rt.IsPrimitive && rt.FullName!="System.IntPtr" && rt.FullName!="System.UIntPtr"){
            var v=new Local(rt); body.Variables.Add(v); body.InitLocals=true;
            body.Instructions.Add(Instruction.Create(OpCodes.Ldloca_S,v));
            body.Instructions.Add(Instruction.Create(OpCodes.Initobj,rt.ToTypeDefOrRef()));
            body.Instructions.Add(Instruction.Create(OpCodes.Ldloc,v));
          }
          else if(rt.FullName=="System.Single") body.Instructions.Add(Instruction.Create(OpCodes.Ldc_R4,0f));
          else if(rt.FullName=="System.Double") body.Instructions.Add(Instruction.Create(OpCodes.Ldc_R8,0d));
          else if(rt.FullName=="System.Int64"||rt.FullName=="System.UInt64") body.Instructions.Add(Instruction.Create(OpCodes.Ldc_I8,0L));
          else if(rt.IsPrimitive||rt.FullName=="System.IntPtr"||rt.FullName=="System.UIntPtr") body.Instructions.Add(Instruction.Create(OpCodes.Ldc_I4_0));
          else body.Instructions.Add(Instruction.Create(OpCodes.Ldnull));
          body.Instructions.Add(Instruction.Create(OpCodes.Ret));
          m.Body=body;
          patched++;
          Console.WriteLine($"patched {Path.GetFileName(path)} {type.FullName}::{m.Name}");
        }
      }
      if(patched>0) mod.Write(path+".tmp");
      if(patched>0){ File.Delete(path); File.Move(path+".tmp",path); }
      Console.WriteLine($"{Path.GetFileName(path)}: {patched}");
    }
    return 0;
  }
}
