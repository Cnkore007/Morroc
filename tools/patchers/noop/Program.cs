using System;
using System.IO;
using System.Linq;
using dnlib.DotNet;
using dnlib.DotNet.Emit;
class P {
  // args: dll Type::Method ...
  static int Main(string[] args){
    var path=args[0];
    using var mod=ModuleDefMD.Load(path);
    foreach(var spec in args.Skip(1)){
      var parts=spec.Split(new[]{"::"},StringSplitOptions.None);
      foreach(var t in mod.GetTypes().Where(t=>t.FullName==parts[0])){
        foreach(var m in t.Methods.Where(m=>m.Name==parts[1])){
          var body=new CilBody();
          if(m.ReturnType.FullName!="System.Void"){
            if(m.ReturnType.IsPrimitive||m.ReturnType.FullName=="System.IntPtr") body.Instructions.Add(Instruction.Create(OpCodes.Ldc_I4_0));
            else if(m.ReturnType.IsValueType){ var v=new Local(m.ReturnType); body.Variables.Add(v); body.InitLocals=true;
              body.Instructions.Add(Instruction.Create(OpCodes.Ldloca_S,v));
              body.Instructions.Add(Instruction.Create(OpCodes.Initobj,m.ReturnType.ToTypeDefOrRef()));
              body.Instructions.Add(Instruction.Create(OpCodes.Ldloc,v)); }
            else body.Instructions.Add(Instruction.Create(OpCodes.Ldnull));
          }
          body.Instructions.Add(Instruction.Create(OpCodes.Ret));
          m.Body=body; m.IsPinvokeImpl=false; m.ImplMap=null;
          Console.WriteLine($"noop {spec}");
        }
      }
    }
    mod.Write(path+".tmp"); File.Delete(path); File.Move(path+".tmp",path);
    return 0;
  }
}
