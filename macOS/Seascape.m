#import "Seascape.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

typedef struct { uint8_t b,g,r,a; } Pixel;
typedef struct { float r,g,b; } RGB;
typedef struct { float sun,cloud,rain,wind,wave,tide; } Conditions;
typedef struct {
    float day,dusk,moon,glow,cloud,squall,speed,chop,tide;
    float horizon, orbX,orbY;
    RGB air, light, water;
} Palette;
static inline float sat(float a){return fminf(1,fmaxf(a,0));}
static inline float ease(float a){a=sat(a); return a*a*(3-2*a);}
static inline float sq(float x){return x*x;}
static inline RGB col(float r,float g,float b){return (RGB){r,g,b};}
static inline RGB mix(RGB a, RGB b,float k){return col(a.r+(b.r-a.r)*k,a.g+(b.g-a.g)*k,a.b+(b.b-a.b)*k);}
static inline RGB add(RGB a, RGB b,float k){return col(a.r+b.r*k,a.g+b.g*k,a.b+b.b*k);}
static inline RGB dim(RGB a,float k){return col(a.r*k,a.g*k,a.b*k);}
static inline uint8_t byte(float x){return (uint8_t)fmaxf(0,fminf(255,x+.5f));}
static inline Pixel pixel(RGB a,float t){return (Pixel){byte(a.b*t),byte(a.g*t),byte(a.r*t),byte(t*255)};}
static inline uint32_t randomBits(uint32_t n){
    n ^= n >> 16; n *= 0x7feb352dU; n ^= n >> 15; n *= 0x846ca68bU; return n^(n>>16);
}
static inline float rand01(uint32_t n){return (randomBits(n)&65535)/65535.f;}
static inline float lattice(int x,int y){return rand01((unsigned)x*27931u+(unsigned)y*7043u);}
static float noise(float x,float y) {
    int u=floorf(x),v=floorf(y);
    float a=ease(x-u),b=ease(y-v);
    float l=lattice(u,v),r=lattice(u+1,v),m=lattice(u,v+1),n=lattice(u+1,v+1);
    return (l+(r-l)*a)*(1-b)+(m+(n-m)*a)*b;
}
static float mist(float x,float y) {
    float a=0,amp=.47f;
    for(int k=0;k<7;++k) {
        a += amp*noise(x,y);
        float u=1.84f*x-.94f*y;
        y=.94f*x+1.84f*y+19; x=u+81;
        amp*=.545f;
    }
    return a;
}
static Palette palette(Conditions c) {
    Palette p={0};
    p.cloud=c.cloud;
    p.squall=sat(c.rain*.48f+c.cloud*.32f+.20f*c.wind);
    p.day=ease((c.sun+10)/24);
    p.dusk=1-ease(fabsf(c.sun+2)/11);
    p.moon=1-ease((c.sun+14)/10);
    p.glow=1-.86f*ease((c.sun+7)/15);
    p.chop=.15f+.50f*c.wave+.35f*c.wind;
    p.speed=.44f+.93f*c.wind+.46f*c.wave;
    p.tide=c.tide;
    p.horizon=.493f-.008f*(p.tide-.5f);
    p.orbX=.677f;
    p.orbY=.204f+.185f*p.dusk;
    p.air=mix(col(35,78,115),col(156,197,212),p.day);
    p.air=mix(p.air,col(223,135,102),p.dusk*.81f);
    p.light=mix(col(174,217,243),col(255,235,197),1-p.moon);
    p.water=mix(col(7,28,47),col(25,77,99),p.day);
    p.water=mix(p.water,col(56,53,79),p.dusk*.8f);
    return p;
}
static CGContextRef canvas(int w,int h) {
    CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx=CGBitmapContextCreate(NULL,w,h,8,w*4,cs,
         kCGBitmapByteOrder32Little|kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(cs);
    return ctx;
}
static id picture(CGContextRef ctx) {
    CGImageRef im=CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    return CFBridgingRelease(im);
}
// A sky plate behind the moving clouds. Coordinates in this renderer increase
// downwards from the top of the display.
static id makeSky(int w,int h,float height,Palette p) {
    CGContextRef c=canvas(w,h);
    Pixel *out=CGBitmapContextGetData(c);
    RGB high=mix(col(3,10,26),col(27,79,123),p.day);
    RGB middle=mix(col(18,43,78),col(79,142,177),p.day);
    middle=mix(middle,col(102,79,116),p.dusk*.68f);
    float radius=.035f;
    for(int j=0;j<h;++j) {
        float v=(j+.5f)/h, y=(j+.5f)/height-p.orbY;
        RGB base=mix(high,middle,sqrtf(v));
        base=mix(base,p.air,v*v*v);
        float band=expf(-sq((1-v)*9));
        for(int i=0;i<w;++i) {
            float u=(i+.5f)/w, x=(i+.5f-w*p.orbX)/height;
            float d=sqrtf(x*x+y*y),r=d/radius;
            RGB a=dim(base,.64f+.36f*ease((u-.04f)*1.8f));
            float glow=(.23f/(1+sq(5*d))+.39f/(1+sq(16*d))+.28f/(1+sq(33*d)));
            a=add(a,p.light,glow*(1-.63f*p.squall));
            a=add(a,col(172,88,44),band*(.17f+p.dusk*.22f)*(.23f+.77f*u));
            uint32_t k=(uint32_t)(j*w+i);
            float z=rand01(k^53433);
            if(z>.99920f) a=add(a,col(173,209,246),p.moon*(1-v)*(.2f+.85f*rand01(k)));
            if(r<1.04f) {
                float texture=mist(x*132+4,y*132+8);
                float sh=p.moon*(.56f-texture)*98;
                RGB body=mix(col(255,243,203),col(221,238,251),p.moon);
                body=add(body,col(1,1,1),sh);
                body=add(body,col(1,1,1),8*(1-r*r));
                a=mix(a,body,sat(.5f+(radius-d)*height));
            }
            a=add(a,col(1,1,1),1.5f*(rand01(k+7)-.5f));
            out[k]=pixel(a,1);
        }
    }
    return picture(c);
}
// Three-dimensional impression from compressed, wind-stretched strata. The
// cloud layer extends beyond the view so it can drift without visible seams.
static id makeClouds(int w,int h,float height,Palette p,float margin) {
    CGContextRef c=canvas(w,h);
    Pixel *out=CGBitmapContextGetData(c);
    RGB shade=mix(col(7,17,40),col(60,80,103),p.day);
    RGB rim=mix(col(96,138,169),col(214,221,219),p.day);
    rim=mix(rim,col(229,143,126),p.dusk*.69f);
    for(int j=0;j<h;++j) {
        float v=(j+.5f)/h;
        float y=(j+.5f)/height;
        float b=logf(1.35f/(1.35f-v));
        for(int i=0;i<w;++i){
            float x=(i+.5f)/height;
            float u=((i+.5f)/w-.5f)*(1+2*margin)+.5f;
            float a=mist(3.9f*x+37,8.4f*b+71);
            float detail=mist(9.8f*x +.33f*a,24*b+5.1f*a+23);
            float t=a*.61f+.39f*detail;
            float density=ease((t-.615f+p.cloud*.235f+.025f*p.squall)*5.8f);
            float edge=ease((t-.475f+p.cloud*.175f)*6)*(1-density);
            float dist=sq((u-p.orbX)*1.70f)+sq(y-p.orbY);
            float lit=1/(1+56*dist);
            float high=.075f+.24f*v+.05f*detail+.48f*edge+lit*(.24f+.40f*edge);
            RGB color=mix(shade,rim,high*(1-.30f*p.squall));
            float opacity=(density*.91f+edge*.35f)*(.37f+.62f*p.cloud);
            opacity*=1-.56f*ease((v-.87f)/.13f);
            out[j*w+i]=pixel(color,sat(opacity));
        }
    }
    return picture(c);
}

static void ink(CGContextRef c,RGB color,float alpha) {
    CGContextSetRGBFillColor(c,color.r/255,color.g/255,color.b/255,alpha);
    CGContextSetRGBStrokeColor(c,color.r/255,color.g/255,color.b/255,alpha);
}
static void box(CGContextRef c,float x,float y,float w,float h) {
    CGContextFillRect(c,CGRectMake(x,y,w,h));
}
static void line(CGContextRef c,float x,float y,float u,float v,float width) {
    CGContextSetLineWidth(c,width);
    CGContextMoveToPoint(c,x,y); CGContextAddLineToPoint(c,u,v); CGContextStrokePath(c);
}
static void ring(CGContextRef c,float x,float y,float r,float width) {
    CGContextSetLineWidth(c,width);
    CGContextStrokeEllipseInRect(c,CGRectMake(x-r,y-r,2*r,2*r));
}
static void gleam(CGContextRef c,RGB color,float x,float y,float r,float opacity){
    for(int i=4;i>=1;i--){
        float d=r*i;
        ink(c,color,opacity/(i*i));
        CGContextFillEllipseInRect(c,CGRectMake(x-d,y-d,2*d,2*d));
    }
}
// A seamless, inclined veil of drizzle. Repeating the same strip twice
// permits continuous motion without regenerating the strokes each frame.
static id makeRain(float aspect,Conditions p) {
    const int w=1280,h=512;
    float tilt=.05f+.28f*p.wind;
    float offset=tilt*h;
    int margin=ceilf(2.2f*offset)+20;
    CGContextRef c=canvas(w+margin,h*2);
    CGContextClearRect(c,CGRectMake(0,0,w+margin,h*2));
    int count=(int)(13500*sqrtf(p.rain)/fmaxf(aspect,.82f));
    for(int i=1;i<=count;++i) {
        float x=rand01(i)*(w+margin+2*offset)-offset, y=rand01(i+30000)*h;
        float z=rand01(i+60000);
        float len=3+z*z*14;
        ink(c,col(172,198,217),(.025f+z*.098f)*(.44f+.56f*p.rain));
        for(int j=-1;j<3;j++) {
            float u=x+offset*j,v=y-j*h;
            line(c,u,v,u+len*tilt,v-len,.36f+z*.74f);
        }
    }
    return picture(c);
}
static id makePier(int w,int h,float height,Palette p) {
    CGContextRef c=canvas(w,h);
    CGContextClearRect(c,CGRectMake(0,0,w,h));
    const float s=height/1000, W=w/s, H=h/s;
    CGContextTranslateCTM(c,0,h);
    CGContextScaleCTM(c,s,-s);
    CGContextTranslateCTM(c,0,H);
    float x=.777f*W;
    float k=fminf(1,W/1420);
    CGContextTranslateCTM(c,x,0);
    CGContextScaleCTM(c,k,k);
    float end=(W-x)/k+8;
    float lights=p.glow;
    RGB steel=mix(col(7,15,28),col(29,48,58),p.day);
    RGB iron=mix(col(13,24,39),col(58,74,79),p.day);
    RGB gold=col(255,174,86), lamp=col(255,227,170), ice=col(175,222,247);
    float deck=-16+4*(p.tide-.5f);
    // Faint dunes and port lights far beyond the pier.
    for(float a=-x/k;a<end;a+=2) {
        float d=1.25f+noise(a*.028f,33)*1.4f+3*ease((a-20)*.012f);
        ink(c,steel,.48f); box(c,a,-d,2.1,d+.3f);
        if(rand01((int)a+2407)>.937)
            gleam(c,rand01((int)a+37)>.62?ice:gold,a,-d,.7f,lights*.68f);
    }
    // Paired piles, bracing, lower deck and the lit walkway.
    for(float a=-270;a<end;a+=24) {
        ink(c,steel,1);
        box(c,a,deck,3.8f,25);
        box(c,a+6,deck,1.35f,25);
        line(c,a+2,deck+1,a+22,0,.8f);
        ink(c,iron,.9f); box(c,a+1,deck,1,25);
    }
    ink(c,steel,1); box(c,-276,deck-6,end+280,8);
    ink(c,iron,1); box(c,-276,deck-16,end+280,10);
    for(float a=-273;a<end;a+=5.5) {
        ink(c,rand01((int)a)>.11f?gold:ice,(.17f+.78f*rand01((int)a+540))*lights);
        box(c,a,deck-13.5f,4.1f,5.6f);
    }
    ink(c,steel,1); box(c,-278,deck-18,end+282,3);
    for(float a=-272;a<end;a+=10) {
        box(c,a,deck-24,.65f,7);
    }
    line(c,-273,deck-24,end,deck-24,.65f);
    // Offshore lookout tower and outboard dive platform.
    float tower=-209, top=deck-107;
    ink(c,steel,1);
    for(int i=0;i<6;++i) {
        float y=top+12+i*13;
        line(c,tower-9,y,tower+9,y+13,1.35f);
        line(c,tower+9,y,tower-9,y+13,1.35f);
        box(c,tower-11,y,22,1.7);
    }
    box(c,tower-10,top+6,2.9,88); box(c,tower+7,top+6,3,88);
    box(c,tower-3,top+4,6,85);
    box(c,tower-15,top,29,11); box(c,tower-17,top-2,33,3);
    line(c,tower,top,tower-15,top-26,1.8f);
    line(c,tower-41,top+4,tower-15,top-26,1.1f);
    line(c,tower-15,top-26,tower+8,top,1);
    line(c,tower-45,top+5,tower+12,top+5,3);
    line(c,tower-43,top+5,tower-43,top+14,.55f);
    ink(c,gold,lights*.82f); box(c,tower-12,top+2,24,2.3);
    gleam(c,col(255,72,48),tower-15,top-26,1.35f,lights);
    // Viewing cabins, luminous concentric wheel rims and radial tension wires.
    float r=79, y=deck-110;
    ink(c,steel,1);
    ring(c,0,y,r,3.8f); ring(c,0,y,r-7,1.5f);
    for(int i=0;i<36;i++) {
        float theta=i*M_PI/18, u=cosf(theta),v=sinf(theta);
        ink(c,steel,.8f);
        line(c,0,y,(r-1)*u,y+(r-1)*v,1.12f);
        ink(c,ice,lights*.48f);
        line(c,0,y,(r-2)*u,y+(r-2)*v,.58f);
        ink(c,iron,1);
        line(c,r*u,y+r*v,(r-7)*cosf(theta+.1745f),y+(r-7)*sinf(theta+.1745f),1);
    }
    ink(c,lamp,lights*.92f); ring(c,0,y,r+1.4f,1.7f);
    ink(c,ice,lights*.90f); ring(c,0,y,r-6.5f,1);
    for(int i=0;i<36;i++) {
        float theta=i*M_PI/18, u=cosf(theta),v=sinf(theta);
        float a=(r+4)*u,b=y+(r+4)*v;
        ink(c,steel,1); box(c,a-3.3,b-1.6f,6.6,6);
        box(c,a-3.9,b-2.7,7.8,1.4);
        ink(c,lamp,lights*.8f); box(c,a-2.4,b-.7,4.8,2.2);
        gleam(c,gold,a,b+1,1.35f,lights*.78f);
        gleam(c,lamp,r*u,y+r*v,1.18f,lights);
    }
    for(int i=-1;i<=1;i+=2) {
        ink(c,steel,1); line(c,0,y,35*i,deck-13,6);
        ink(c,lamp,lights*.79f); line(c,0,y,35*i,deck-13,1);
    }
    gleam(c,steel,0,y,7,1); gleam(c,lamp,0,y,3.9f,lights);
    // The terraced restaurant and the glazed round pavilion.
    for(int i=0;i<3;i++) {
        float a=i==0?-164:i==1?-50:102, width=i==0?57:i==1?109:76;
        float b=deck-33-(i==0?5:0);
        ink(c,steel,1); box(c,a,b,width,17);
        ink(c,iron,1); box(c,a-3,b-3,width+6,3);
        for(float u=a+2;u<a+width-4;u+=6) {
            ink(c,lamp,lights*(.24f+.68f*rand01((int)u)));
            box(c,u,b+2,4.8,8);
        }
        ink(c,gold,lights*.72f); box(c,a-2,b-1,width+4,.85f);
    }
    for(float a=-273;a<end;a+=33) {
        ink(c,steel,1); box(c,a,deck-30,1,13);
        gleam(c,lamp,a,deck-31,1.6,lights);
        gleam(c,gold,a,deck-6,1.85,lights*.82f);
    }
    gleam(c,col(232,57,51),-276,deck-17,1.6f,lights);
    return picture(c);
}

// Bilinear samples from a small repeating roughness field. Each train of
// waves travels at a different speed and the perspective grows toward shore.
static inline float swell(const float *f,float x,float y) {
    int i=floorf(x),j=floorf(y);
    float a=x-i,b=y-j; b=b*b*(3-2*b); a=a*a*(3-2*a);
    int l=i&255,r=(i+1)&255,t=(j&255)<<8,d=((j+1)&255)<<8;
    return (f[t+l]*(1-a)+f[t+r]*a)*(1-b)+(f[d+l]*(1-a)+f[d+r]*a)*b;
}
static id ocean(int w,int h,float aspect,Palette p,float time,const float *field,
                const Pixel *pier,int pw,int ph) {
    CGContextRef ctx=canvas(w,h);
    Pixel *out=CGBitmapContextGetData(ctx);
    float t=time;
    float flutter=.54f+p.chop*.78f;
    float visual=.60f+.40f*p.tide;
    float beam=(.73f+.22f*p.dusk)*(1-.68f*p.squall-.25f*p.cloud);
    float pierStart=.777f-.27f/fmaxf(1.42f,aspect);
    RGB sky=mix(p.air,col(72,88,103),p.squall*.39f);
    RGB gold=mix(col(247,133,52),col(247,173,88),p.dusk);
    for(int j=0;j<h;++j) {
        float v=(j+.5f)/h;
        float z=logf(.062f+v)*39;
        float scale=.62f/sqrtf(.085f+v);
        float distance=1/(1+v*7);
        float focus=1/(.016f+(.04f+.083f*p.chop)*sqrtf(v));
        float pierFade=1/(1+sq(v*3.1f));
        float blue=.26f+.6f*distance;
        RGB tone=mix(p.water,sky,blue*.64f);
        for(int i=0;i<w;++i){
            float u=(i+.5f)/w;
            float x=(u-.5f)*aspect*scale;
            float a=swell(field,x*10+t*.13f,z*.54f-t*.58f);
            float b=swell(field,x*24-t*.30f,z*1.75f-t*1.09f+.73f*a);
            float d=swell(field,x*56+t*.61f,z*3.1f-t*1.62f+.55f*b);
            float e=swell(field,x*133-t*1.1f,z*6.7f-t*2.25f+.45f*d);
            float slope=.46f*a+.57f*b+.37f*d+.22f*e;
            float facets=sat(.49f+.74f*slope*flutter);
            float glint=sq(sq(facets))*facets;
            float dx=(u-p.orbX)*focus;
            float moonpath=1/(1+sq(dx+.58f*(b-e)));
            float glare=1/(1+sq(dx*2.9f+1.6f*(b-e)));
            RGB color=dim(tone,.54f+.76f*facets);
            color=add(color,p.light,(.12f+.28f*glint)*moonpath*beam);
            color=add(color,p.light,(.097f+.093f*distance)*glint);
            color=add(color,p.light,(.053f+.74f*glare+1.04f*moonpath)*beam*glint);
            if (u>pierStart-.018f) {
                float offset=(.0006f+v*.028f)*flutter*(a*.41f+d+.32f*e);
                float rx=sat(u+offset);
                float height=v*(.75f+.43f*slope)+(.018f+v*.12f)*e;
                int row=ph-1-(int)(sat(fabsf(height))* (ph-1));
                Pixel q=pier[row*pw+(int)(rx*(pw-1))];
                RGB reflected=col(q.r,q.g,q.b);
                float amount=.58f*q.a/255.f*pierFade;
                color=add(dim(color,1-amount),reflected,.54f*pierFade);
                float spacing=(rx-.777f)*fmaxf(aspect,1.42f)*30.303f+8.27273f;
                float lamp=sq(sat(1.f-2.65f*fabsf(spacing-roundf(spacing))));
                float trail=(.10f+lamp*.91f)*sq(sat(.49f+.96f*(d-b*.57f+e*.39f)));
                color=add(color,gold,p.glow*trail*pierFade*ease((rx-pierStart)*170));
            }
            float foam=ease((slope+.23f*e-1.10f+.36f*p.chop)*6);
            color=add(color,p.light,foam*(.08f+.16f*p.chop)*visual);
            color=dim(color,.63f+.37f*ease((u-.04f)*1.8f));
            out[j*w+i]=pixel(color,1);
        }
    }
    return picture(ctx);
}

@implementation Seascape {
    CALayer *_sky,*_clouds,*_pier,*_sea,*_rain;
    Conditions _weather;
    Palette _palette;
    int _pw,_ph,_sw,_sh;
    NSSize _canvas;
    NSData *_pierData;
    NSMutableData *_field;
    NSTimer *_timer;
    double _seconds,_lastTime;
}
- (instancetype)initWithFrame:(NSRect)frame {
    if ((self=[super init])) {
        _layer=CALayer.layer;
        _layer.frame=frame;
        self.layer.masksToBounds=YES;
        self.layer.backgroundColor=NSColor.blackColor.CGColor;
        _sky=CALayer.layer; _clouds=CALayer.layer;
        _pier=CALayer.layer; _sea=CALayer.layer; _rain=CALayer.layer;
        for(CALayer *layer in @[_sky,_clouds,_pier,_sea,_rain]) {
            layer.minificationFilter=kCAFilterLinear;
            [self.layer addSublayer:layer];
        }
        _field=[NSMutableData dataWithLength:256*256*sizeof(float)];
        float *f=_field.mutableBytes;
        for(int i=0;i<65536;i++) f[i]=2*rand01(i+2333)-1;
        [self updateSun:NAN cloud:NAN rain:NAN wind:NAN wave:NAN tide:NAN];
    }
    return self;
}
- (void)updateSun:(double)altitude cloud:(double)cloud rain:(double)rain
             wind:(double)wind wave:(double)wave tide:(double)tide {
    Conditions c={(isfinite(altitude)?altitude:-18),
        (isfinite(cloud)?sat(cloud*.01f):.44f),
        (isfinite(rain)?sat(rain/4):0),
        (isfinite(wind)?sat(wind/18):.31f),
        (isfinite(wave)?sat(wave/3):.35f),
        (isfinite(tide)?sat(tide):.5f)};
    if (!memcmp(&_weather,&c,sizeof c)&&_sky.contents) return;
    _weather=c;
    [self rebuild];
}
- (void)rebuild {
    NSSize frame=self.layer.bounds.size;
    if (frame.width<1||frame.height<1||!_sky) return;
    _canvas=frame;
    float w=frame.width,h=frame.height;
    _palette=palette(_weather);
    float water=roundf(h*(1-_palette.horizon));
    float top=h-water;
    const float margin=.085f;
    float aspect=w/h;
    _pw=MAX(10,MIN(3200,MAX(1200,(int)(w*1.8))));
    _ph=MAX(10,MIN(2000,(int)roundf(_pw*top/w)));
    // Use rectangular samples for the long, low swells. This caps CPU
    // cost on large Retina displays while leaving small lights crisp.
    _sw=MAX(10,MIN(716,MAX(384,(int)(w*.46f))));
    _sh=MAX(10,MIN(392,(int)roundf(_sw*1.65f*water/w)));
    int cw=MIN(1360,_pw);
    int ch=MAX(10,MIN(960,(int)roundf(cw*top/w)));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _sky.frame=_pier.frame=CGRectMake(0,water,w,top);
    _clouds.frame=CGRectMake(-w*margin,water,w*(1+2*margin),top);
    _sea.frame=CGRectMake(0,0,w,water);
    _sky.contents=makeSky(_pw,_ph,_pw/aspect,_palette);
    _clouds.contents=makeClouds(roundf(cw*(1+2*margin)),ch,cw/aspect,_palette,margin);
    _pier.contents=makePier(_pw,_ph,_pw/aspect,_palette);
    _rain.contents=_weather.rain>.001f ? makeRain(aspect,_weather):nil;
    if (_rain.contents) {
        CGImageRef rain=(__bridge CGImageRef)_rain.contents;
        _rain.bounds=CGRectMake(0,0,w*CGImageGetWidth(rain)/1280.f,h*2);
    }
    CGImageRef pier=(__bridge CGImageRef)_pier.contents;
    _pierData=CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(pier)));
    [self drawSea];
    [CATransaction commit];
}
- (void)layout {
    if (!NSEqualSizes(_canvas,self.layer.bounds.size)) [self rebuild];
}
- (void)drawSea {
    if (!_pierData) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _sea.contents=ocean(_sw,_sh,_canvas.width/_canvas.height,_palette,_seconds,_field.bytes,_pierData.bytes,_pw,_ph);
    if (_rain.contents) {
        float offset=fmod(_seconds*.69,1.)-.5;
        float tilt=.05f+.28f*_weather.wind;
        _rain.position=CGPointMake(_canvas.width*(.5f+.4f*tilt*offset),_canvas.height*(.5f-offset));
    }
    _clouds.position=CGPointMake(_canvas.width*(.5+.081*sin(_seconds*.016)),_sky.position.y);
    [CATransaction commit];
}
- (void)step {
    double now=CACurrentMediaTime();
    _seconds+=MIN(.18,now-_lastTime)*_palette.speed;
    _lastTime=now;
    [self drawSea];
}
- (void)start {
    if (_timer) return;
    _lastTime=CACurrentMediaTime();
    __weak Seascape *weakSelf=self;
    _timer=[NSTimer timerWithTimeInterval:1./12 repeats:YES block:^(NSTimer *timer) {
        Seascape *view=weakSelf;
        if(view) [view step]; else [timer invalidate];
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}
- (void)stop {[_timer invalidate]; _timer=nil;}
- (void)dealloc { [_timer invalidate]; }
@end
