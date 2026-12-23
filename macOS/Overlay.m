#import "Overlay.h"
#import <math.h>

#define L(n,e) (nl?@n:@e)
#define F(...) [NSString stringWithFormat:__VA_ARGS__]
static NSColor *white(double a) { return [NSColor colorWithSRGBRed:.96 green:.982 blue:1 alpha:a]; }
static NSColor *aqua(double a) { return [NSColor colorWithSRGBRed:.51 green:.936 blue:.89 alpha:a]; }
static NSColor *amber(double a) { return [NSColor colorWithSRGBRed:1 green:.81 blue:.58 alpha:a]; }
static NSColor *ink(double a) { return [NSColor colorWithSRGBRed:.014 green:.055 blue:.108 alpha:a]; }
static NSFont* sf(double size, double weight) {return [NSFont monospacedDigitSystemFontOfSize:size weight:weight];}
static NSFont* serif(double size) {return [NSFont fontWithName:@"Georgia" size:size] ?: sf(size,-.3);}
static double text(NSString *s,double x,double y,double max,NSFont *font,NSColor *color,double kern,int align) {
    if (!s.length||max<=0) return 0;
    NSDictionary *attrs=@{NSFontAttributeName:font, NSForegroundColorAttributeName:color, NSKernAttributeName:@(kern)};
    NSSize size=[s sizeWithAttributes:attrs];
    double k=MIN(1.,max/MAX(size.width,1.));
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *m=[NSAffineTransform transform];
    [m translateXBy:x-(align==1?.5:align==2?1:0)*size.width*k yBy:y-size.height*k*.5];
    [m scaleBy:k]; [m concat];
    [s drawAtPoint:NSZeroPoint withAttributes:attrs];
    [NSGraphicsContext restoreGraphicsState];
    return size.width*k;
}
static void stroke(double x,double y,double xx,double yy,NSColor *c,double w) {
    NSBezierPath *path=[NSBezierPath bezierPath];
    [path moveToPoint:NSMakePoint(x,y)]; [path lineToPoint:NSMakePoint(xx,yy)];
    path.lineWidth=w; path.lineCapStyle=NSLineCapStyleRound; [c setStroke]; [path stroke];
}
static void dot(double x,double y,double r,NSColor *c) {
    [c setFill]; [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(x-r,y-r,2*r,2*r)] fill];
}
static void arrow(double x,double y,double r,NSInteger d,NSColor *c) {
    double weight=MAX(1.,r*.102);
    stroke(x-r,y+d*r,x+r,y-d*r,c,weight);
    stroke(x+r,y-d*r,x-r*.44,y-d*r,c,weight);
    stroke(x+r,y-d*r,x+r,y+d*r*.44,c,weight);
}
static void swell(double x,double y,double w,NSColor *c) {
    NSBezierPath *p=[NSBezierPath bezierPath];
    for(int k=-1;k<=1;k++) {
        double base=y+k*w*.215;
        [p moveToPoint:NSMakePoint(x,base)];
        [p curveToPoint:NSMakePoint(x+w,base) controlPoint1:NSMakePoint(x+w*.33,base-w*.32)
          controlPoint2:NSMakePoint(x+w*.67,base+w*.32)];
    }
    p.lineWidth=w*.064; p.lineCapStyle=NSLineCapStyleRound;
    [c setStroke]; [p stroke];
}
static void gradient(CGContextRef ctx,CGFloat w,CGFloat h) {
    CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGFloat fade[]={.008,.035,.075,.29, .008,.035,.075,.03, .008,.035,.075,.01, .008,.035,.075,.83, .008,.035,.075,.965};
    CGFloat fpos[]={0,.25,.49,.69,1};
    CGGradientRef g=CGGradientCreateWithColorComponents(rgb,fade,fpos,5);
    CGContextDrawLinearGradient(ctx,g,CGPointZero,CGPointMake(0,h),0);CGGradientRelease(g);
    CGFloat shade[]={.01,.035,.086,.43, .01,.035,.086,.17, .01,.035,.086,0};
    CGFloat spos[]={0,.36,.78};
    g=CGGradientCreateWithColorComponents(rgb,shade,spos,3);
    CGContextDrawLinearGradient(ctx,g,CGPointZero,CGPointMake(w,0),0);CGGradientRelease(g);CGColorSpaceRelease(rgb);
}
static NSString *clockAt(double t) { return KZTime(t,@"HH:mm",YES); }
static NSString *KZDecimal(double v,int places,BOOL nl) {
    if(!isfinite(v))return @"—";
    NSString *s=F(@"%.*f",places,v);
    return nl?[s stringByReplacingOccurrencesOfString:@"." withString:@","]:s;
}
static NSString *nap(double cm) {
    if(!isfinite(cm)) return @"—";
    long v=lround(cm);
    return F(@"%@%ld cm NAP",v>0?@"+":v<0?@"−":@"",labs(v));
}
static NSString *remaining(double t,BOOL nl) {
    int m=MAX(1,(int)ceil(t/60));
    if (m<60) return F(L("over %d min","in %d min"),m);
    if (m%60==0) return F(L("over %d u","in %d h"),m/60);
    return F(L("over %d u %02d min","in %d h %02d min"),m/60,m%60);
}
static NSString *direction(double deg,BOOL nl) {
    if (!isfinite(deg)) return @"";
    NSArray *names=nl?@[@"N",@"NNO",@"NO",@"ONO",@"O",@"OZO",@"ZO",@"ZZO",@"Z",@"ZZW",@"ZW",@"WZW",@"W",@"WNW",@"NW",@"NNW"]:
        @[@"N",@"NNE",@"NE",@"ENE",@"E",@"ESE",@"SE",@"SSE",@"S",@"SSW",@"SW",@"WSW",@"W",@"WNW",@"NW",@"NNW"];
    return names[(int)floor(deg/22.5+.5)%16];
}
static NSString *source(NSDictionary *v,BOOL nl) {
    if (!v) return L("Geen recente gegevens","No recent data");
    NSString *station=[v[@"station"] componentsSeparatedByString:@" · "].firstObject;
    if ([v[@"model"] boolValue]) station=L("Open-Meteo · model","Open-Meteo · model");
    return F(@"%@  ·  %@",station,clockAt([v[@"time"] doubleValue]));
}
static void graph(KZReport *r,NSRect frame,double u,BOOL nl) {
    double x=frame.origin.x,y=frame.origin.y,w=frame.size.width,h=frame.size.height;
    if(!r.prediction.count) {
        text(L("Geen recente getijcurve","Tide curve unavailable"),x,y+h*.45,w,sf(14*u,0),white(.72),0,0);
        return;
    }
    double t0=r.now-3*3600,t1=r.now+13*3600;
    double lo=INFINITY,hi=-INFINITY;
    for(NSArray *series in @[r.levels?:@[],r.prediction])for(NSArray *pt in series){
        double t=[pt[0] doubleValue],v=[pt[1] doubleValue];
        if (t<t0 || t>t1) continue;
        lo=MIN(lo,v);hi=MAX(hi,v);
    }
    if (!isfinite(lo)||hi-lo<1) return;
    double mid=(hi+lo)/2.,span=MAX(55,(hi-lo)*1.13);
    double (^X)(double)=^double(double t){ return x+w*(t-t0)/(t1-t0); };
    double (^Y)(double)=^double(double v){ return y+h*(.5-(v-mid)/span); };
    double nowX=X(r.now);
    for(double t=ceil(t0/10800.)*10800.;t<t1;t+=10800.) {
        double tx=X(t);if (fabs(tx-nowX)<54*u || tx<x+12*u || tx>x+w-12*u) continue;
        stroke(tx,y,tx,y+h,white(.115),.75*u);
        text(clockAt(t),tx,y+h+16*u,64*u,sf(12*u,.02),white(.7),.2*u,1);
    }
    if (Y(0)>y && Y(0)<y+h) stroke(x,Y(0),x+w,Y(0),white(.16),.8*u);
    stroke(nowX,y-3*u,nowX,y+h,aqua(.54),u);
    text(L("NU","NOW"),nowX,y+h+16*u,68*u,sf(11*u,.3),aqua(1),1.2*u,1);
    NSArray *seriesSet=@[r.prediction,r.levels?:@[]];
    double split=isfinite(r.measured)?r.measured:t0;
    for (int j=0;j<2;j++) {
        NSBezierPath *p=[NSBezierPath bezierPath];
        double prev=-INFINITY;
        for (NSArray *pt in seriesSet[j]) {
            double t=[pt[0] doubleValue],v=[pt[1] doubleValue];
            if (t<t0 || t>t1 || (j==0 && t<split) || (j==1&&(!isfinite(r.measured)||t>split))) continue;
            NSPoint q=NSMakePoint(X(t),Y(v));
            if (t-prev>1500) [p moveToPoint:q]; else [p lineToPoint:q]; prev=t;
        }
        p.lineWidth=u*(j?2.45:2);p.lineJoinStyle=NSLineJoinStyleRound;p.lineCapStyle=NSLineCapStyleRound;
        if(!j){CGFloat d[]={4*u,5*u};[p setLineDash:d count:2 phase:0];}
        [(j?aqua(.95):white(.78)) setStroke];[p stroke];
    }
    for(NSArray *p in @[r.high?:@[],r.low?:@[]]) {
        if (!p.count) continue;
        double t=[p[0] doubleValue],v=KZHeight(r.prediction,t);
        if(t<=t1 && isfinite(v)) {dot(X(t),Y(v),4*u,ink(1));dot(X(t),Y(v),2.85*u,amber(1));}
    }
    double v=KZHeight(r.prediction,r.now);
    if (isfinite(v)) {
        dot(nowX,Y(v),10*u,aqua(.14));dot(nowX,Y(v),5.5*u,ink(.98));dot(nowX,Y(v),3.7*u,aqua(1));
    }
}

static void weatherIcon(NSString *name,double x,double y,double w) {
    NSImage *im=[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    if (!im) return;
    NSSize size=im.size;
    double factor=w/MAX(size.width,size.height);
    NSRect b=NSMakeRect(x,y-size.height*factor*.5,size.width*factor,size.height*factor);
    CGContextRef ctx=NSGraphicsContext.currentContext.CGContext;
    CGContextSaveGState(ctx);
    CGContextBeginTransparencyLayer(ctx,NULL);
    [im drawInRect:b fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    [aqua(.95) setFill];NSRectFillUsingOperation(b,NSCompositingOperationSourceIn);
    CGContextEndTransparencyLayer(ctx);
    CGContextRestoreGState(ctx);
}
static void weatherBlock(KZReport *r,int row,double x,double y,double w,double u,BOOL nl) {
    NSString *key=@[@"wind",@"wave",@"sea"][row];
    NSString *label=@[L("Wind","Wind"),L("Golven op zee","Offshore waves"),L("Zeewater","Sea temperature")][row];
    NSString *symbol=@[@"wind",@"water.waves",@"thermometer.medium"][row];
    NSString *value=@"—";
    NSDictionary *v=r.weather[key];
    if (v) {
        double n=[r reading:key];
        if(row==0) {
            NSDictionary *d=r.weather[@"direction"];
            BOOL match=[d[@"station"] isEqual:v[@"station"]] && fabs([d[@"time"] doubleValue]-[v[@"time"] doubleValue])<=1200;
            value=F(@"%@  %.0f km/h",match?direction([r reading:@"direction"],nl):@"",n*3.6);
        } else value=F(@"%@ %@",KZDecimal(n,row==1?2:1,nl),row==1?@"m":@"°C");
    }
    weatherIcon(symbol,x,y,30*u);
    double inset=44*u;
    text(label,x+inset,y-9*u,(w-inset)*.48,sf(16*u,.12),white(.94),0,0);
    text(value,x+w,y-10*u,(w-inset)*.51,sf(21*u,.18),white(1),0,2);
    text(source(v,nl),x+inset,y+14*u,w-inset,sf(13.5*u,0),white(.72),.16*u,0);
}
static void turnBlock(NSArray *event,BOOL high,double now,double x,double y,double w,double u,BOOL nl) {
    NSString *desc=high?L("HOOGWATER","HIGH TIDE"):L("LAAGWATER","LOW TIDE");
    double t=[event[0] doubleValue];
    arrow(x+6*u,y,5*u,high?1:-1,amber(.98));
    double label=text(desc,x+23*u,y,w*.47,sf(13*u,.25),amber(.98),1.95*u,0);
    if(event) text(nap([event[1] doubleValue]),x+label+39*u,y,w-label-40*u,sf(13.5*u,.02),white(.78),0,0);
    double number=text(event ? clockAt(t):@"—",x-1*u,y+39*u,w*.47,sf(34*u,-.08),white(.98),-.5*u,0);
    if(event) text(remaining(t-now,nl),x+number+15*u,y+43*u,w-number-17*u,sf(16*u,.02),white(.79),0,0);
}
static void describe(KZReport *r,BOOL nl,BOOL loading,BOOL offline,NSString **title,NSString **sub,NSString **level) {
    BOOL up=r.flow==1;
    NSString *status=up?L("Vloed","Flood tide"):L("Eb","Ebb tide");
    NSString *detail=up?L("Het water komt op","Water rising"):L("Het water zakt","Water falling");
    if (r.turning) {
        NSArray *event=r.now-[r.last[0] doubleValue]<=480?r.last:r.next;
        BOOL high=[event[2] isEqual:@"HW"];
        status=high?L("Hoogwater","High tide"):L("Laagwater","Low tide");
        detail=high?L("Van vloed naar eb","Turning to ebb"):L("Van eb naar vloed","Turning to flood");
    } else if (r.conflict || r.steady || r.insufficient) {
        status=up?L("Vloed verwacht","Flood forecast"):L("Eb verwacht","Ebb forecast");
        if (r.conflict)
            detail=up?L("De gemeten waterstand daalt nog","Readings are still falling"):
                      L("De gemeten waterstand stijgt nog","Readings are still rising");
        else if (r.steady)
            detail=L("De waterstand is vrijwel gelijk gebleven","Readings are nearly level");
        else if (!r.forecastOnly) detail=L("Te weinig peilingen om de richting te bevestigen","Too few readings to confirm the direction");
        else detail=L("Geen recente waterstandsmeting","No recent water level reading");
    }
    if (!r.flow) {
        status=loading?L("Even geduld","Loading"):L("Geen getijdata","No tide data");
        detail=loading?L("Waterstanden ophalen…","Checking water levels…"):
                      L("Geen betrouwbare getijstand beschikbaar","No reliable tide information available");
    }
    NSString *reading=@"";
    if (isfinite(r.height)) reading=F(@"%@    ·    %@",nap(r.height),r.forecastOnly?
            (r.astronomical?L("astronomisch getij","astronomical tide"):L("verwachting","forecast")):
            F(L("gemeten om %@","measured at %@"),clockAt(r.measured)));
    if (!isfinite(r.height) && r.flow) reading=L("Getijverwachting · geen recente peiling","Forecast · no recent reading");
    if (offline && !r.flow && !isfinite(r.height)) reading=L("Automatisch opnieuw proberen","Retrying automatically");
    *title=status;*sub=detail;*level=reading;
}
static double infoScale(double w, double h) {
    double u=w<h*1.13?MIN(w/680.,h/1030.):MIN(w/1320.,h/870.);
    return MIN(MAX(1.,u),MIN(.92*w/695.,.90*h/604.));
}
NSRect KZDonationFrame(NSSize size) {
    double k=infoScale(size.width,size.height);
    return NSMakeRect((size.width-342*k)/2,(size.height-604*k)/2+22*k,342*k,40*k);
}
static void details(CGFloat w,CGFloat h,KZReport *r,BOOL nl) {
    double fac=infoScale(w,h),b=695*fac;
    double x=w/2-b/2,y=(h-604*fac)/2;
    [ink(.985) setFill];
    NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x,y,b,604*fac) xRadius:22*fac yRadius:22*fac];
    [path fill];[white(.26) setStroke];path.lineWidth=fac;[path stroke];
    double left=x+32*fac,right=x+b-32*fac,width=right-left;
    text(L("Kustgegevens","Coastal data"),left,y+47*fac,width*.66,serif(33*fac),white(1),0,0);
    text(L("T  ·  ENGLISH","T  ·  NEDERLANDS"),right,y+47*fac,width*.30,sf(12*fac,.22),aqua(.97),1.2*fac,2);
    text(L("Scheveningen is het referentiestation voor Kijkduin.","Scheveningen is the reference station for Kijkduin."),left,y+88*fac,width,sf(16*fac,.08),white(.96),0,0);
    NSString *tideSource=r.astronomical?L("Astronomisch getij, zonder weerinvloed","Astronomical tide without weather effects"):
        r.prediction.count||r.next?L("Rijkswaterstaat · verwachting met weersinvloed","Rijkswaterstaat · weather-adjusted forecast"):L("Geen recente verwachting","No recent forecast");
    text(tideSource,left,y+116*fac,width,sf(16*fac,0),white(.86),0,0);
    if(isfinite(r.surge)){
        NSString *opzet=F(L("Afwijking van het astronomisch getij   %+.0f cm","Departure from astronomical tide   %+.0f cm"),r.surge);
        text(opzet,left,y+144*fac,width,sf(16*fac,.12),amber(1),0,0);
    }
    stroke(left,y+171*fac,right,y+171*fac,white(.21),fac);
    NSArray *fields=@[@"wind",@"wave",@"sea",@"air",@"cloud",@"rain"];
    NSArray *names=@[L("Wind","Wind"),L("Significante golfhoogte","Significant wave height"),
        L("Zeetemperatuur","Sea temperature"),L("Luchttemperatuur","Air temperature"),L("Bewolking","Cloud cover"),L("Neerslag","Precipitation")];
    NSArray *units=@[@"m/s",@"m",@"°C",@"°C",@"%",@"mm/h"];
    for (int i=0;i<6;i++) {
        NSDictionary *s=r.weather[fields[i]]; double yy=y+(202+34*i)*fac;
        text(names[i],left,yy,width*.28,sf(14.5*fac,.2),white(.93),0,0);
        NSString *where=s?F(@"%@   %@",s[@"station"],clockAt([s[@"time"] doubleValue])):L("Geen recente waarde","No recent value");
        if (!nl) where=[where stringByReplacingOccurrencesOfString:@"Noordzee" withString:@"North Sea"];
        text(where,left+width*.316,yy,width*.5,sf(13*fac,.03),white(.74),0,0);
        NSString *value=s?F(@"%@ %@",KZDecimal([r reading:fields[i]],i==1?2:i==4?0:1,nl),units[i]):@"—";
        text(value,right,yy,width*.17,sf(15*fac,.18),aqua(1),0,2);
    }
    stroke(left,y+406*fac,right,y+406*fac,white(.21),fac);
    text(L("Golven zijn op zee gemeten of berekend. De branding kan afwijken.","Offshore waves are measured or modelled. Surf conditions may differ."),left,y+435*fac,width,sf(14*fac,.05),white(.84),0,0);
    text(L("Dit beeld geeft geen zwemadvies en is niet geschikt voor navigatie.","For information only. Do not use for navigation or swimming decisions."),left,y+458*fac,width,sf(14*fac,.05),white(.84),0,0);
    text(L("Waterinfo  ·  HMC  ·  Open-Meteo (model)","Waterinfo  ·  HMC  ·  Open-Meteo (model)"),left,y+507*fac,width*.64,sf(14*fac,.1),white(.9),0,0);
    text(L("I  /  ESC    Sluiten","I  /  ESC    Close"),right,y+507*fac,width*.32,sf(14*fac,.18),aqua(1),.6*fac,2);
}

id KZOverlay(CGSize size,CGFloat scale,KZReport *r,BOOL nl,BOOL info,BOOL loading,BOOL offline) {
    CGFloat w=size.width,h=size.height;
    if (w<10||h<10) return nil;
    scale=MIN(scale,MIN(4608./w,3456./h));
    size_t width=ceil(w*scale),height=ceil(h*scale);
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx=CGBitmapContextCreate(NULL,width,height,8,width*4,space,kCGBitmapByteOrder32Little|kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(space);
    if (!ctx) return nil;
    CGContextTranslateCTM(ctx,0,height);
    CGContextScaleCTM(ctx,width/w,-(CGFloat)height/h);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:ctx flipped:YES];
    gradient(ctx,w,h);
    BOOL narrow=w<h*1.13;
    double u=narrow?MIN(w/680.,h/1030.):MIN(w/1320.,h/870.);
    double left=w*.061,right=w-left,span=right-left;
    double header=h*.082;
    NSShadow *shadow=[NSShadow new];
    shadow.shadowOffset=NSMakeSize(0,-1.2*u);
    shadow.shadowBlurRadius=6*u;shadow.shadowColor=ink(.75);[shadow set];
    swell(left,header,34*u,aqua(1));
    text(L("KIJKDUIN   ·   LOOSDUINEN","KIJKDUIN   ·   LOOSDUINEN"),left+49*u,header,span*.58,sf(15*u,.27),white(.99),2.65*u,0);
    text(clockAt(r.now),right,header-4*u,span*.34,sf(39*u,-.15),white(1),-.6*u,2);
    text(KZTime(r.now,@"EEEE d MMMM",nl),right,header+29*u,span*.33,sf(15*u,.04),white(.93),.3*u,2);
    NSString *title=nil,*sub=nil,*level=nil;
    describe(r,nl,loading,offline,&title,&sub,&level);
    double heroY=h*.238;
    double maxW=narrow?span*.84:MIN(w*.5,680*u);
    BOOL showArrow=r.flow && !r.turning && !r.conflict && !r.steady && !r.insufficient;
    double titleWidth=text(title,left-5*u,heroY,maxW-(showArrow?75*u:0),serif(119*u),white(1),-3.1*u,0);
    if(showArrow) arrow(left+titleWidth+40*u,heroY+8*u,17*u,r.flow,aqua(.99));
    text(sub,left+1*u,heroY+90*u,maxW,sf(26*u,.04),aqua(1),.10*u,0);
    text(level,left+1*u,heroY+131*u,maxW,sf(19*u,.02),white(.93),.16*u,0);
    shadow.shadowColor=NSColor.clearColor;[shadow set];
    double blockY=h*(narrow?.606:.671);
    double graphW=narrow?span:span*.577;
    BOOL highFirst=!r.next || [r.next[2] isEqual:@"HW"];
    turnBlock(highFirst?r.high:r.low,highFirst,r.now,left,blockY,graphW*.49,u,nl);
    turnBlock(highFirst?r.low:r.high,!highFirst,r.now,left+graphW*.535,blockY,graphW*.465,u,nl);
    double graphTop=blockY+86*u,graphBot=narrow?h*.77:h*.874;
    graph(r,NSMakeRect(left,graphTop,graphW,MAX(20*u,graphBot-graphTop)),u,nl);
    if (narrow) {
        for(int i=0;i<3;i++) weatherBlock(r,i,left,h*(.824+.047*i),span,u*.85,nl);
    } else {
        double cut=left+span*.625,start=left+span*.67;
        stroke(cut,blockY-6*u,cut,h*.894,white(.2),u);
        for(int i=0;i<3;i++) weatherBlock(r,i,start,h*(.69+.087*i),right-start,u,nl);
    }
    NSString *base=F(@"%@  ·  Scheveningen",L("Rijkswaterstaat","Rijkswaterstaat"));
    if(r.archive && r.fetched>0 && r.now-r.fetched<21600) base=F(L("%@   ·   bewaard om %@","%@   ·   saved at %@"),base,clockAt(r.fetched));
    else if(offline) base=[base stringByAppendingString:L("   ·   offline","   ·   offline")];
    else if(r.astronomical) base=[base stringByAppendingString:L("   ·   astronomisch","   ·   astronomical")];
    else base=[base stringByAppendingString:L("   ·   getijverwachting","   ·   tide forecast")];
    if (offline && r.fetched>0 && r.now-r.fetched<21600)
        base=F(L("RWS Scheveningen  ·  offline  ·  bewaard om %@","RWS Scheveningen  ·  offline  ·  saved at %@"),clockAt(r.fetched));
    double fy=h*.956;
    text(base,left,fy,span*.48,sf(13*u,.08),white(.74),.17*u,0);
    NSString *rightLine=L("Open-Meteo  ·  model","Open-Meteo  ·  model");
    if (r.weather[@"air"]) rightLine=F(@"Kijkduin  %@ °C   ·   %@",KZDecimal([r reading:@"air"],1,nl),rightLine);
    text(rightLine,right,fy,span*.46,sf(13*u,.08),white(.74),.17*u,2);
    if(!narrow && r.prediction.count) {
        double middle=w*.50;
        stroke(middle-105*u,fy,middle-87*u,fy,aqua(.99),2*u);
        text(L("Meting","Reading"),middle-80*u,fy,63*u,sf(12*u,.08),white(.78),0,0);
        for (int j=0;j<3;j++) stroke(middle-12*u+j*7*u,fy,middle-9*u+j*7*u,fy,white(.9),1.8*u);
        text(L("Verwachting","Forecast"),middle+14*u,fy,105*u,sf(12*u,.08),white(.78),0,0);
    }
    if(info) {
        [ink(.37) setFill]; NSRectFillUsingOperation(NSMakeRect(0,0,w,h),NSCompositingOperationSourceOver);
        details(w,h,r,nl);
    }
    [NSGraphicsContext restoreGraphicsState];
    CGImageRef pic=CGBitmapContextCreateImage(ctx);CGContextRelease(ctx);
    return CFBridgingRelease(pic);
}
