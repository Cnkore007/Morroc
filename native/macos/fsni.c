#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <sys/stat.h>
#include <sys/mman.h>
#include <unistd.h>
#include <fcntl.h>
static char g_sa[4096], g_pd[4096];
static int g_err;
int fsni_startup(const char* sa, const char* pd){
  if(sa) strncpy(g_sa,sa,sizeof(g_sa)-1);
  if(pd) strncpy(g_pd,pd,sizeof(g_pd)-1);
  fprintf(stderr,"[fsni] startup sa=%s pd=%s\n",g_sa,g_pd);
  return 0;
}
static void resolve(const char* in, char* out, size_t n){
  if(in[0]=='/'||!g_sa[0]){ strncpy(out,in,n-1); out[n-1]=0; return; }
  snprintf(out,n,"%s/%s",g_sa,in);
}
void* fsni_open(const char* name, int mode){
  char path[8192]; resolve(name,path,sizeof(path));
  const char* m = (mode==1)?"wb":(mode==2)?"r+b":"rb";
  FILE* f=fopen(path,m);
  if(!f && path[0]!='/') f=fopen(name,m);
  if(!f){ g_err=errno; fprintf(stderr,"[fsni] open fail %s errno=%d\n",path,errno); return NULL; }
  return f;
}
int fsni_read(void* fp, void* buf, int len){ size_t r=fread(buf,1,len,(FILE*)fp); if(r==0&&ferror((FILE*)fp)){g_err=errno;return -1;} return (int)r; }
int fsni_write(void* fp, void* buf, int len){ size_t r=fwrite(buf,1,len,(FILE*)fp); return (int)r; }
int fsni_seek(void* fp, int offset, int origin){ return fseek((FILE*)fp,offset,origin); }
int fsni_close(void* fp){ return fclose((FILE*)fp); }
int fsni_getsize(void* fp){ long cur=ftell((FILE*)fp); fseek((FILE*)fp,0,SEEK_END); long s=ftell((FILE*)fp); fseek((FILE*)fp,cur,SEEK_SET); return (int)s; }
int fsni_remove(const char* p){ char path[8192]; resolve(p,path,sizeof(path)); return remove(path); }
int fsni_rename(const char* a, const char* b){ char pa[8192],pb[8192]; resolve(a,pa,sizeof(pa)); resolve(b,pb,sizeof(pb)); return rename(pa,pb); }
int fsni_exists(const char* p, int flags){ char path[8192]; resolve(p,path,sizeof(path)); struct stat st; return stat(path,&st)==0; }
void* fsni_alloc(int size){ return malloc(size); }
void fsni_free(void* p){ free(p); }
char* fsni_strdup(const char* s, int* len){ if(len)*len=strlen(s); return strdup(s); }
int fsni_strlen(const char* s){ return strlen(s); }
char* fsni_strndup(const char* s, int len){ return strndup(s,len); }
void* fsni_memdup(void* s, int len){ void* p=malloc(len); memcpy(p,s,len); return p; }
void fsni_cleanup(void){}
void* fsni_mmap(void* fp, long offset, int size, int prot, int flags){
  int fd=fileno((FILE*)fp);
  void* p=mmap(NULL,size,PROT_READ,MAP_PRIVATE,fd,offset);
  return p==MAP_FAILED?NULL:p;
}
int fsni_munmap(void* p, int size){ return munmap(p,size); }
int fsni_get_last_error(char* buf, int n){ if(buf&&n>0) snprintf(buf,n,"errno=%d %s",g_err,strerror(g_err)); return g_err; }
