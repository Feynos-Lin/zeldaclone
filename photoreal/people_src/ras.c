#include <math.h>
#include <stdlib.h>
// interpolate vertex attributes over UV triangles into an SxS image; cov = coverage
void raster(int S,int nt,const float*uv,const int*tri,const int*vid,int na,const float*at,float*img,unsigned char*cov){
 for(int t=0;t<nt;t++){ float x[3],y[3]; for(int k=0;k<3;k++){int u=tri[t*3+k]; x[k]=uv[u*2]*S-.5f; y[k]=(1-uv[u*2+1])*S-.5f;}
  float d=(y[1]-y[2])*(x[0]-x[2])+(x[2]-x[1])*(y[0]-y[2]); if(fabsf(d)<1e-9)continue;
  int x0=floorf(fminf(x[0],fminf(x[1],x[2])))-1,x1=ceilf(fmaxf(x[0],fmaxf(x[1],x[2])))+1,y0=floorf(fminf(y[0],fminf(y[1],y[2])))-1,y1=ceilf(fmaxf(y[0],fmaxf(y[1],y[2])))+1;
  if(x0<0)x0=0;if(y0<0)y0=0;if(x1>=S)x1=S-1;if(y1>=S)y1=S-1;
  for(int j=y0;j<=y1;j++)for(int i=x0;i<=x1;i++){ float a=((y[1]-y[2])*(i-x[2])+(x[2]-x[1])*(j-y[2]))/d,b=((y[2]-y[0])*(i-x[2])+(x[0]-x[2])*(j-y[2]))/d,c=1-a-b; int in=a>=-1e-4&&b>=-1e-4&&c>=-1e-4; long q=(long)j*S+i;
   if(!in&&(cov[q]||a<-.6||b<-.6||c<-.6))continue; if(!in&&(a<-.25f||b<-.25f||c<-.25f))continue; if(cov[q]==2)continue; cov[q]=in?2:1; for(int k=0;k<na;k++) img[q*na+k]=a*at[vid[t*3]*na+k]+b*at[vid[t*3+1]*na+k]+c*at[vid[t*3+2]*na+k]; } } }
static inline float h3(int x,int y,int z,int s){ unsigned n=(unsigned)x*374761393u+(unsigned)y*668265263u+(unsigned)z*2147483647u*3u+(unsigned)s*1274126177u; n=(n^(n>>13))*1274126177u; n^=n>>16; return (n&0xffffff)/8388608.f-1.f; }
static float vn(float x,float y,float z,int s){ int X=floorf(x),Y=floorf(y),Z=floorf(z); x-=X;y-=Y;z-=Z; float u=x*x*(3-2*x),v=y*y*(3-2*y),w=z*z*(3-2*z),r=0; for(int i=0;i<2;i++)for(int j=0;j<2;j++)for(int k=0;k<2;k++) r+=h3(X+i,Y+j,Z+k,s)*(i?u:1-u)*(j?v:1-v)*(k?w:1-w); return r; }
void fbm(long n,const float*p,const unsigned char*m,float f,int oct,float gain,int seed,float*o){ for(long i=0;i<n;i++){ if(!m[i]){o[i]=0;continue;} float a=1,s=0,q=f; for(int k=0;k<oct;k++){ s+=a*vn(p[i*3]*q+7,p[i*3+1]*q+3,p[i*3+2]*q+5,seed+k); a*=gain;q*=2.03f;} o[i]=s; } }
// cellular distance (pores, freckles): F1 of jittered points; id value of the nearest
void cell(long n,const float*p,const unsigned char*m,float f,int seed,float*o,float*idv){ for(long i=0;i<n;i++){ if(!m[i]){o[i]=1;idv[i]=0;continue;} float x=p[i*3]*f,y=p[i*3+1]*f,z=p[i*3+2]*f; int X=floorf(x),Y=floorf(y),Z=floorf(z); float b=9,bi=0; for(int a=-1;a<2;a++)for(int c=-1;c<2;c++)for(int e=-1;e<2;e++){ int u=X+a,v=Y+c,w=Z+e; float dx=u+.5f+.45f*h3(u,v,w,seed)-x,dy=v+.5f+.45f*h3(u,v,w,seed+1)-y,dz=w+.5f+.45f*h3(u,v,w,seed+2)-z,d=dx*dx+dy*dy+dz*dz; if(d<b){b=d;bi=h3(u,v,w,seed+3);} } o[i]=sqrtf(b); idv[i]=bi; } }
