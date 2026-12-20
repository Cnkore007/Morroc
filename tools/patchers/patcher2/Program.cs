using System;
using System.IO;
using System.Linq;
using Mono.Cecil;
using Mono.Cecil.Cil;
class P2 {
  static int Main(string[] args){
    var path=args[0];
    var resolver=new DefaultAssemblyResolver();
    resolver.AddSearchDirectory(Path.GetDirectoryName(Path.GetFullPath(path)));
    var extraDirs=Environment.GetEnvironmentVariable("RO3_MANAGED_SEARCH_DIRS");
    if(!string.IsNullOrWhiteSpace(extraDirs)){
      foreach(var dir in extraDirs.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)){
        if(Directory.Exists(dir)) resolver.AddSearchDirectory(dir);
      }
    }
    for(int i=1;i+1<args.Length;i++){
      if(args[i]=="--search-dir" && Directory.Exists(args[i+1])){
        resolver.AddSearchDirectory(args[i+1]);
        i++;
      }
    }
    using var asm=AssemblyDefinition.ReadAssembly(path,new ReaderParameters{AssemblyResolver=resolver,ReadWrite=true});
    var mod=asm.MainModule;
    var tsType=mod.GetTypes().First(t=>t.FullName=="Phonest.Core.IO.ExecutorTaskScheduler").BaseType;
    var getDefault=new MethodReference("get_Default",tsType,tsType){HasThis=false};
    foreach(var t in mod.GetTypes()){
      foreach(var m in t.Methods){
        if(!m.HasBody) continue;
        var ins=m.Body.Instructions;
        for(int i=0;i<ins.Count;i++){
          if(ins[i].OpCode==OpCodes.Newobj && ins[i].Operand is MethodReference mr && mr.DeclaringType.FullName=="Phonest.Core.IO.ExecutorTaskScheduler"){
            Console.WriteLine($"replacing in {t.FullName}::{m.Name}");
            if(i>0 && ins[i-1].OpCode==OpCodes.Ldarg_0) ins[i-1].OpCode=OpCodes.Nop;
            ins[i].OpCode=OpCodes.Call;
            ins[i].Operand=getDefault;
          }
        }
      }
    }
    asm.Write(); return 0;
  }
}
