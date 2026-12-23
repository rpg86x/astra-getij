#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#include <math.h>

// A 1024-point master with a transparent margin around the macOS silhouette.
typedef CGContextRef Canvas;
typedef struct { CGFloat r,g,b,a; } Ink;
#define RGB(hex, alpha) (Ink){((hex>>16)&255)/255.,((hex>>8)&255)/255.,(hex&255)/255.,alpha}
#define P(x,y) CGPointMake(x,y)
static const CGBitmapInfo format=kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big;
static void color(Canvas c, Ink x) { CGContextSetRGBFillColor(c,x.r,x.g,x.b,x.a); }
static void gradient(Canvas c, CGPoint a,CGPoint b, Ink x, Ink y, Ink z, CGFloat mid) {
    CGColorSpaceRef space=CGBitmapContextGetColorSpace(c);
    CGFloat values[12]={x.r,x.g,x.b,x.a,y.r,y.g,y.b,y.a,z.r,z.g,z.b,z.a};
    CGFloat stops[3]={0,mid,1};
    CGGradientRef g=CGGradientCreateWithColorComponents(space,values,stops,3);
    CGContextDrawLinearGradient(c,g,a,b,kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(g);
}
static void glow(Canvas c, CGPoint p, CGFloat radius, Ink x, CGFloat softness) {
    CGFloat values[]={x.r,x.g,x.b,x.a, x.r,x.g,x.b,.45*x.a, x.r,x.g,x.b,.1*x.a, x.r,x.g,x.b,0};
    CGFloat stops[]={0,softness*.5,softness,1};
    CGGradientRef g=CGGradientCreateWithColorComponents(CGBitmapContextGetColorSpace(c),values,stops,4);
    CGContextDrawRadialGradient(c,g,p,0,p,radius,0);
    CGGradientRelease(g);
}
static void star(Canvas c, CGFloat x,CGFloat y,CGFloat r,CGFloat power) {
    glow(c,P(x,y),2.6*r,RGB(0x87e9ff,.5*power),.5);
    color(c,RGB(0xedfaff,power));
    CGContextBeginPath(c);
    CGContextMoveToPoint(c,x,y+r);
    CGContextAddQuadCurveToPoint(c,x+.07*r,y+.10*r,x+.72*r,y);
    CGContextAddQuadCurveToPoint(c,x+.07*r,y-.10*r,x,y-r);
    CGContextAddQuadCurveToPoint(c,x-.07*r,y-.10*r,x-.72*r,y);
    CGContextAddQuadCurveToPoint(c,x-.07*r,y+.10*r,x,y+r);
    CGContextFillPath(c);
}
static CGPathRef frame(void) {
    CGMutablePathRef p=CGPathCreateMutable();
    CGPathMoveToPoint(p,NULL,336,924);
    CGPathAddLineToPoint(p,NULL,688,924);
    CGPathAddCurveToPoint(p,NULL,860,924,924,860,924,688);
    CGPathAddLineToPoint(p,NULL,924,336);
    CGPathAddCurveToPoint(p,NULL,924,164,860,100,688,100);
    CGPathAddLineToPoint(p,NULL,336,100);
    CGPathAddCurveToPoint(p,NULL,164,100,100,164,100,336);
    CGPathAddLineToPoint(p,NULL,100,688);
    CGPathAddCurveToPoint(p,NULL,100,860,164,924,336,924);
    CGPathCloseSubpath(p);
    return p;
}
static void wave(Canvas c, CGFloat v[14], Ink top, Ink middle, Ink bottom, CGFloat horizon, CGFloat depth, Ink rim) {
    CGMutablePathRef path=CGPathCreateMutable();
    CGPathMoveToPoint(path,NULL,v[0],v[1]);
    CGPathAddCurveToPoint(path,NULL,v[2],v[3],v[4],v[5],v[6],v[7]);
    CGPathAddCurveToPoint(path,NULL,v[8],v[9],v[10],v[11],v[12],v[13]);
    CGPathAddLineToPoint(path,NULL,1024,0);
    CGPathAddLineToPoint(path,NULL,0,0);
    CGPathCloseSubpath(path);
    CGContextSaveGState(c);
    CGContextAddPath(c,path);
    CGContextClip(c);
    gradient(c,P(470,horizon),P(535,depth),top,middle,bottom,.46);
    CGContextAddPath(c,path);
    CGContextSetRGBStrokeColor(c,rim.r,rim.g,rim.b,rim.a);
    CGContextSetLineWidth(c,7);
    CGContextStrokePath(c);
    CGContextRestoreGState(c);
    CGPathRelease(path);
}
static void paint(Canvas c) {
    CGPathRef tile=frame();
    CGContextSaveGState(c);
    CGContextAddPath(c,tile);
    CGContextClip(c);
    gradient(c,P(520,932),P(520,385),RGB(0x03122f,1),RGB(0x17496c,1),RGB(0xee9381,1),.54);
    glow(c,P(512,488),413,RGB(0xff9769,.83),.77);
    glow(c,P(512,555),249,RGB(0xffce95,.78),.89);

    for(int i=1;i<=88;i++) {
        CGFloat x=110+fmod(i*193.9+22*sin(i),800),y=578+fmod(i*97.85+cos(i)*44,339);
        if(hypot(x-512,y-551)<204 || hypot(x-268,y-738)<49 || hypot(x-717,y-806)<38 ||
           hypot(x-783,y-626)<27 || hypot(x-445,y-832)<27 || hypot(x-335,y-665)<15) continue;
        CGFloat r=1+(i%6)*.36;
        color(c,RGB(0xc9f9ff,.29+(i%8)*.075));
        CGContextFillEllipseInRect(c,CGRectMake(x-r,y-r,2*r,2*r));
    }
    star(c,268,738,33,.98);
    star(c,717,806,21,.98);
    star(c,783,626,13,.83);
    star(c,445,832,11,.88);
    star(c,335,665,7,.8);

    CGContextSaveGState(c);
    CGContextAddEllipseInRect(c,CGRectMake(351,382,322,322));
    CGContextClip(c);
    gradient(c,P(512,704),P(512,400),RGB(0xfff6d5,1),RGB(0xffcb99,1),RGB(0xff8a71,1),.56);
    CGContextRestoreGState(c);

    // Distant sea and the tapering path of sunset light.
    CGContextSaveGState(c);
    CGContextClipToRect(c,CGRectMake(0,0,1024,482));
    gradient(c,P(512,482),P(512,340),RGB(0xffaa78,1),RGB(0xdd7e71,1),RGB(0x507399,1),.27);
    glow(c,P(509,478),220,RGB(0xffdea0,.9),.77);
    for(int i=0;i<8;i++){
        CGFloat w=288-28*i,x=512-w/2+13*sin(i*1.35);
        color(c,RGB(0xffebbe,.7-i*.06));
        CGContextFillEllipseInRect(c,CGRectMake(x,475-10*i,w,5));
    }
    CGContextRestoreGState(c);
    CGFloat far[]={0,472, 244,330, 358,472, 554,430, 746,389, 765,502, 1024,463};
    wave(c,far,RGB(0x9beae4,1),RGB(0x2995a3,1),RGB(0x15537b,1),475,313,RGB(0xe4f6df,.76));
    CGFloat mid[]={0,420, 209,520, 311,401, 525,346, 740,291, 905,336, 1024,284};
    wave(c,mid,RGB(0x89fbe6,1),RGB(0x139daa,1),RGB(0x0b4372,1),459,210,RGB(0xc5fff0,.83));
    CGFloat front[]={0,259, 218,138, 442,206, 616,312, 804,429, 929,363, 1024,261};
    wave(c,front,RGB(0x6eeddf,1),RGB(0x167e94,1),RGB(0x092e58,1),375,90,RGB(0x94ffff,.96));
    CGFloat near[]={0,281, 276,443, 440,197, 677,201, 866,204, 945,280, 1024,346};
    wave(c,near,RGB(0x236b91,1),RGB(0x134670,1),RGB(0x0a2449,1),338,82,RGB(0x60cbc9,.91));

    CGContextSetLineWidth(c,9);
    CGContextSetRGBStrokeColor(c,1,1,1,.17);
    CGContextAddPath(c,tile);
    CGContextStrokePath(c);
    CGContextRestoreGState(c);
    CGPathRelease(tile);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc!=2) { fprintf(stderr,"usage: Icon output.iconset\n"); return 1; }
        NSURL *dest=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]] isDirectory:YES];
        if (![NSFileManager.defaultManager createDirectoryAtURL:dest withIntermediateDirectories:YES attributes:nil error:NULL]) return 2;
        CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        Canvas master=CGBitmapContextCreate(NULL,2048,2048,8,8192,space,format);
        if (!master) return 3;
        CGContextScaleCTM(master,2,2);
        paint(master);
        CGImageRef image=CGBitmapContextCreateImage(master);
        CGContextRelease(master);
        for (int p=16;p<=512;p*=2) {
            if(p==64) continue;
            for (int s=1;s<=2;s++) {
                int n=p*s;
                Canvas canvas=CGBitmapContextCreate(NULL,n,n,8,4*n,space,format);
                CGContextSetInterpolationQuality(canvas,kCGInterpolationHigh);
                CGContextDrawImage(canvas,CGRectMake(0,0,n,n),image);
                CGImageRef small=CGBitmapContextCreateImage(canvas);
                NSString *name=[NSString stringWithFormat:@"icon_%dx%d%@.png",p,p,s==1?@"":@"@2x"];
                NSURL *out=[dest URLByAppendingPathComponent:name];
                CGImageDestinationRef file=CGImageDestinationCreateWithURL((__bridge CFURLRef)out,CFSTR("public.png"),1,NULL);
                if (!file) return 4;
                CGImageDestinationAddImage(file,small,NULL);
                if (!CGImageDestinationFinalize(file)) return 5;
                CFRelease(file);
                CGImageRelease(small);
                CGContextRelease(canvas);
            }
        }
        CGImageRelease(image);
        CGColorSpaceRelease(space);
    }
    return 0;
}
