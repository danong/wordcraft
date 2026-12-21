shader_type canvas_item;
render_mode unshaded, blend_disabled;
float hash(vec2 p){
 vec3 v=fract(p.xyx*.1031);
 v+=dot(v,v.yzx+33.33);
 return fract((v.x+v.y)*v.z);
}
float n(vec2 p){
 vec2 i=floor(p),u=fract(p);
 u=u*u*(3.-2.*u);
 return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);
}
float wash(vec2 p){
 float v=0.,a=.51;
 for(int i=0;i<7;i++){
  v+=a*n(p); p=mat2(vec2(1.73,1.24),vec2(-1.24,1.73))*p+7.;a*=.51;
 }
 return v;
}
float sq(float x){return x*x;}
float bell(float x){return exp(-x*x);}
float ramp(float a,float b,float x){return smoothstep(0.,1.,(x-a)/(b-a));}

// Sections of a brush stroke, in paper coordinates.
vec2 section(float x){
 float t=ramp(272.,548.,x);
 float y=mix(316.+11.*sin((x-225.)*.037)+3.*sin((x-175.)*.017),249.,t);
 y-=18.*bell((x-413.)/70.);
 y+=8.*sin((x-444.)*.032)*bell((x-385.)/118.)+14.*sq(max(x-567.,0.)/230.);
 float r=mix(4.+2.*sin(x*.041)+9.*ramp(183.,320.,x),178.,t);
 r*=sqrt(max(0.,1.-sq(max(x-555.,0.)/238.)));
 return vec2(y,r);
}

float stroke(vec2 p){
 vec2 s=section(p.x);
 float d=abs(p.y-s.x)-s.y;
 if(p.x>555.){
  d=(length(vec2((p.x-555.)/238.,(p.y-s.x)/178.))-1.)*190.;
 }
 if(p.x<109.){
  vec2 q=p-vec2(109.,section(109.).x-51.);
  float t=atan(-q.x,q.y);
  d=abs(length(q)-51.+12.*sq(t/2.7))-max(0.,section(109.).y*(1.-t/2.7));
  d=max(d,(t-2.7)*30.);
 }
 return d;
}

float sheet(vec2 p){
 vec2 g=vec2(p.x+p.y,p.y-p.x)*vec2(.043,.165);
 return .71*wash(g+vec2(.15,.55)*wash(p*.155))+.22*wash(p*.052)+.07*n(g*3.);
}
vec3 paper(vec2 p){
 float relief=sheet(p+.55)-sheet(p-.55);
 float fiber=hash(floor(p*2.))-.5;
 float grain=1.03*relief+.038*fiber+.105*(wash(p*.15)-.5);
 return vec3(.957,.881,.782)+grain*vec3(.75,1.,1.14);
}

float slit(vec2 p,float side){
 // Longitude on the dome compresses the far corner.
 float lon=asin(clamp((p.x-555.)/238.,-.99,.99));
 float x=(lon-.747)*side;
 float u=(x-.174)/(.132-.009*side);
 float v=(p.y-272.+x*89.+1.15*sq(u)+side*.45)/10.8;
 return abs(v)+u*u-.99;
}

vec3 sky(vec2 p){
 vec2 q=p-vec2(462.,152.);
 float arc=q.y+.58*q.x-.0029*sq(q.x);
 float u=q.x-.31*q.y;
 float veil=bell(arc/47.)*bell(u/90.);
 float light=bell(arc/21.)*bell((u+6.)/64.);
 float core=bell((arc+4.)/9.)*bell((u+14.)/27.);
 return vec3(.13,.175,.24)*veil+vec3(.28,.32,.37)*light+vec3(.45,.407,.36)*core;
}
vec3 bead(vec3 col,vec2 p,vec2 c,float r){
 vec2 q=(p-c)/r;
 float d=length(q);
 col*=1.-.66*bell(length(q-.53)*.91);
 vec3 ink=vec3(.035,.041,.065)+vec3(.26,.31,.4)*pow(min(d,1.),6.)*(.6+.35*q.y);
 ink+=1.3*bell(length(q+vec2(.44,.54))*5.);
 return mix(col,ink,ramp(.6,-.6,(d-1.)*r));
}

mat2 rot(float a){return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));}
vec3 drop(vec3 base,vec2 page,vec2 at,float heading,float size,float tilt,float yaw,vec3 tint){
 vec2 local=page-at;
 if(length(local)>size*670.)return base;
 mat2 turn=rot(-heading);
 vec2 contact=turn*local/size+vec2(555.,249.);
 vec2 screen=rot(yaw)*local/size;
 screen.y*=cos(tilt);
 vec2 axis=rot(yaw+heading)*vec2(1.,0.);
 axis.y*=cos(tilt);
 float bearing=atan(axis.y,axis.x);
 vec2 view=screen;
 view.y+=sin(tilt)*72.;
 vec2 dome=rot(-bearing)*view+vec2(555.,249.);
 vec2 p=mix(contact,dome,ramp(228.,465.,mix(contact.x,dome.x,.67)));
 float fine=wash(p*.45)-.5;
 float tooth=sheet(p)-.5;
 vec2 warp=vec2(wash(p*.017),wash(p*.015+56.))-.5;
 vec2 flow=p+warp*40.;
 flow.y+=.32*flow.x+9.*sin(flow.x*.045); flow.x*=.53;
 float cloud=wash(flow*.034+wash(flow*.055)*1.8)-.5;
 float wet=ramp(246.,458.,p.x);
 float rear=ramp(640.,300.,p.x);
 float rough=warp.x*14.+cloud*7.+fine*3.;
 float d=stroke(p)+(rough+tooth*2.)*(.23+.42*rear+.43*ramp(353.,412.,p.y));
 float shadow=stroke(contact-turn*vec2(103.,121.));
 float ambient=stroke(contact-turn*vec2(9.,15.));
 vec3 col=base*(1.-vec3(.37)*ramp(112.,-86.,shadow)*wet
   -.49*ramp(52.,-33.,ambient)*ramp(170.,442.,p.x));
 // Wash expands through paper at the retreating contact line.
 float fringe=bell((p.x-367.)/133.)*(.68+1.22*bell((p.y-400.)/73.))+.095*bell((p.x-104.)/70.)+.15*bell((p.x-230.)/64.);
 float bleed=stroke(p+vec2(warp.x,warp.y)*127.*fringe-vec2(-14.,13.)*fringe);
 float depth=(28.-bleed/(.012+fringe)+cloud*203.+tooth*122.+fine*68.)/90.;
 float dye=ramp(-.16,1.26,depth);
 vec3 indigo=vec3(.053,.096,.174)+cloud*vec3(.24,.3,.42)+tooth*.27;
 col=mix(col,indigo,dye*.95*ramp(119.,13.,bleed));
 float seep=fringe*ramp(300.,412.,p.y)+.48*ramp(165.,57.,p.x);
 float feather=seep*seep*5.;
 float opacity=ramp(.55+feather,-.55-feather,d+seep*(cloud*16.+tooth*22.+fine*15.));
 if(opacity>0.){
  vec2 q=(p-vec2(555.,249.))/vec2(238.,178.);
  float pigment=clamp(.5+cloud*2.1+fine*.39,0.,1.);
  float plume=ramp(585.,330.,flow.x/.53+cloud*102.+(p.y-324.)*-.52);
  vec3 ink=vec3(.036,.032,.035)+vec3(.005,.012,.031)*pigment;
  ink+=ramp(179.,328.,p.x)*plume*vec3(.27,.34,.46)*sq(pigment);
  ink+=.024*fine+.016*(hash(floor(2.*p))-.5);
  ink+=vec3(.017,.052,.135)*bell(length((p-vec2(590.,154.))/vec2(42.,19.)))*pigment;
  float edge=exp(min(0.,d)/12.);
  ink+=vec3(.32,.39,.48)*bell((d+8.)/3.4)*bell((p.x-419.)/42.)*ramp(270.,150.,p.y);
  float glint=bell((d+4.+warp.y*4.)/1.33);
  float shine=bell((p.x-332.)/39.)+bell((p.x-666.)/43.)+.24*bell((p.x-179.)/46.);
  ink+=edge*(.09+.17*pigment)*mix(vec3(.44,.59,.91),vec3(1.,.85,.74),ramp(580.,781.,p.x));
  ink+=vec3(.82,.9,1.)*(.09+1.23*pigment)*shine*(glint+.24*edge);
  ink+=sky(rot(bearing-yaw*.6)*(p-vec2(555.,249.))-vec2(0.,sin(tilt)*14.)+vec2(555.,249.)+warp*9.+cloud*5.+fine*1.7)*(.83+.59*cloud+.3*fine);
  ink+=vec3(.27,.36,.52)*bell((d+14.)/2.4)*bell((p.x-587.)/58.)*ramp(250.,156.,p.y);
  ink+=vec3(1.3,1.25,1.2)*bell((d+8.)/1.7)*bell((p.x-727.)/20.)*ramp(220.,146.,p.y);
  ink+=vec3(.89,.77,.61)*bell((d+7.)/1.2)*bell((p.x-415.)/20.)*ramp(250.,138.,p.y);
  ink=mix(ink,col,clamp(seep*.25+plume*ramp(-54.,0.,d)*(.14+.35*seep),0.,.86));
  ink+=vec3(.64,.74,.9)*bell((d+2.)/.86)*bell((p.x-303.)/27.)*ramp(329.,304.,p.y);
  ink+=tint*bell((d+12.)/10.)*bell((p.x-735.)/52.)*ramp(258.,160.,p.y);
  vec2 gaze=p-rot(-bearing)*vec2(0.,sin(tilt)*31.);
 gaze.x+=16.*sin(tilt);
 float eye=min(slit(gaze,1.),slit(gaze,-1.));
  ink=mix(ink,paper(page)*1.09,ramp(.4,-.4,eye+tooth*.23));
  col=mix(col,ink,opacity);
 }
 col=bead(col,p,vec2(259.,319.),2.3);
 col=bead(col,p,vec2(224.,291.),1.65);
 col=bead(col,p,vec2(459.,472.),1.55);
 col=bead(col,p,vec2(423.,504.),1.4);
 col=bead(col,p,vec2(501.,427.),8.);
 col=bead(col,p,vec2(474.,459.),3.7);
 col=bead(col,p,vec2(480.,445.),1.7);
 col=bead(col,p,vec2(271.,section(271.).x-9.),5.);
 col=bead(col,p,vec2(447.,467.),2.);
 return col;
}

// Bake once. Rendering over black and white recovers straight alpha for
// translucent pigment, the cast shadow and the capillary fringe together.
uniform bool stock;
void fragment(){
 if(stock){
  COLOR=vec4(paper(UV*256.),1.);
 }else{
  vec2 grid=UV*vec2(8.,4.);
  float angle=(floor(grid.x)+floor(grid.y)*8.)*TAU/32.;
  vec2 p=(fract(grid)-.5)*1216.;
  vec3 rim=vec3(.195,.216,.25);
  vec3 dark=drop(vec3(0.),p,vec2(0.),angle,1.,radians(37.),0.,rim);
  vec3 pale=drop(vec3(1.),p,vec2(0.),angle,1.,radians(37.),0.,rim);
  float a=clamp(1.-(pale.r-dark.r),0.,1.);
  COLOR=vec4(dark/max(a,.001),a);
 }
}
