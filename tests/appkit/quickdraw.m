#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>
/* the quick ways of drawing against the plain one: kCGBlendModeSourceAtop on an opaque picture gives what "normal" gives, pixel by pixel in floats */
int main(void){@autoreleasepool{srand(5);CGColorSpaceRef s=CGColorSpaceCreateDeviceRGB();int worst=0;
uint32_t infos[3]={kCGImageAlphaPremultipliedFirst|kCGBitmapByteOrder32Little,kCGImageAlphaPremultipliedLast,kCGImageAlphaNoneSkipFirst|kCGBitmapByteOrder32Little};
for(int k=0;k<600;k++)@autoreleasepool{CGContextRef c[2];unsigned seed=rand();uint32_t info=infos[k%3];
 for(int z=0;z<2;z++){srand(seed);c[z]=CGBitmapContextCreate(NULL,120,90,8,480,s,info);CGContextSetRGBFillColor(c[z],.2,.5,.9,1);CGContextFillRect(c[z],CGRectMake(0,0,120,90));
  #define R (rand()/(double)RAND_MAX)
  CGContextSetBlendMode(c[z],z?kCGBlendModeSourceAtop:kCGBlendModeNormal);
  for(int n=0;n<3;n++){CGContextSaveGState(c[z]);if(rand()%4==0){CGContextAddEllipseInRect(c[z],CGRectMake(R*40,R*30,70,60));CGContextClip(c[z]);}CGContextSetAlpha(c[z],rand()%2?1:R);double r=R,g=R,b=R,a=rand()%2?1:R;CGContextSetRGBFillColor(c[z],r,g,b,a);CGContextSetRGBStrokeColor(c[z],g,r,b,a);
   switch(rand()%5){case 0:{double x=R*50,y=R*40;CGPathRef p=CGPathCreateWithRoundedRect(CGRectMake(x,y,60,40),9,9,NULL);CGContextAddPath(c[z],p);CGContextFillPath(c[z]);CGPathRelease(p);break;}
   case 1:{CGContextBeginPath(c[z]);for(int i=0;i<9;i++){double x=R*120,y=R*90;if(i)CGContextAddLineToPoint(c[z],x,y);else CGContextMoveToPoint(c[z],x,y);}if(rand()%2)CGContextEOFillPath(c[z]);else CGContextFillPath(c[z]);break;}
   case 2:{CGContextSetLineWidth(c[z],1+R*8);CGContextBeginPath(c[z]);for(int i=0;i<6;i++){double x=R*120,y=R*90;if(i)CGContextAddLineToPoint(c[z],x,y);else CGContextMoveToPoint(c[z],x,y);}CGContextStrokePath(c[z]);break;}
   case 3:{CGContextRef q=CGBitmapContextCreate(NULL,16,16,8,64,s,rand()%2?infos[0]:infos[1]);CGContextSetRGBFillColor(q,r,b,g,.7);CGContextFillEllipseInRect(q,CGRectMake(0,0,16,16));CGContextSetRGBFillColor(q,b,r,g,1);CGContextFillRect(q,CGRectMake(3,3,5,9));CGImageRef im=CGBitmapContextCreateImage(q);double x=rand()%60,y=rand()%40,w=rand()%2?16:10+R*70;CGContextDrawImage(c[z],CGRectMake(x,y,w,w),im);CGImageRelease(im);CGContextRelease(q);break;}
   default:{NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:c[z] flipped:NO];double an=rand()%2?90:R*360;NSGradient*gr=[[NSGradient alloc]initWithStartingColor:[NSColor colorWithSRGBRed:r green:g blue:b alpha:a] endingColor:[NSColor colorWithSRGBRed:b green:r blue:g alpha:1]];[gr drawInRect:NSMakeRect(10,10,80,60) angle:an];}}
   CGContextRestoreGState(c[z]);}}
 uint8_t*a=CGBitmapContextGetData(c[0]),*b=CGBitmapContextGetData(c[1]);for(int i=0;i<480*90;i++){if(k%3==2&&i%4==3)continue;int d=abs(a[i]-b[i]);if(d>worst){worst=d;if(d>4)printf("case %d byte %d: %d and %d\n",k,i,a[i],b[i]);}}CGContextRelease(c[0]);CGContextRelease(c[1]);}
printf("worst %d\n%s\n",worst,worst<=4?"QUICK OK":"QUICK BAD");return worst>4;}}
