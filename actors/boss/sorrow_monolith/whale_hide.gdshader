shader_type spatial;
uniform float song : hint_range(0.,1.) = 0.;
varying vec3 pos;
void vertex(){pos=VERTEX;}

float hash(vec2 p) {return fract(sin(dot(p,vec2(41.13,73.51)))*43758.5);}
void fragment(){
	// U runs nose to tail. V goes around the whole animal; flank is zero on either side.
	float u=UV.x;
	float flank=sin(UV.y*6.283185);
	float grain=sin(pos.z*9.0+sin(pos.x*8.2)+2.4*sin(pos.y*7.0))*0.5+0.5;
	vec3 back=mix(vec3(0.031,0.042,0.085),vec3(0.055,0.070,0.124),grain*0.42);
	float jaw_y=-0.12-0.11*sin(u*8.0);
	float belly=1.0-smoothstep(jaw_y-0.2,jaw_y+0.08,flank);
	vec3 skin=mix(back,vec3(0.155,0.17,0.208),belly*0.84);
	float mouth=(1.0-smoothstep(0.005,0.024,abs(flank-jaw_y))) * (1.0-smoothstep(0.21,0.32,u));
	skin=mix(skin,vec3(0.009,0.016,0.028),mouth*0.93);
	vec2 patch=(vec2(u,flank)-vec2(0.31,0.33))/vec2(0.157,0.215);
	vec2 cells=vec2(u*124.0,flank*27.0);
	vec2 id=floor(cells);
	vec2 spot=fract(cells)-0.5-(vec2(hash(id),hash(id+11.0))-0.5)*0.55;
	float salt=(1.0-smoothstep(0.075,0.16+0.08*hash(id+5.),length(spot)))
		* (1.0-smoothstep(0.43,1.05,length(patch))) * step(0.31,hash(id+3.0));
	float marks=0.;
	for(int i=0;i<2;i++){
		float t=(u-(0.54+float(i)*0.055))/(0.25-float(i)*0.04);
		float stripe=0.55-0.19*float(i)-0.44*t+0.043*sin(t*4.2);
		float width=0.017*sin(3.14159*clamp(t,0.,1.));
		marks=max(marks,(1.-smoothstep(width*0.3,width+0.006,abs(flank-stripe)))
			*smoothstep(0.,0.08,t)*(1.-smoothstep(0.90,1.,t)));
	}
	skin=mix(skin,vec3(0.64,0.69,0.74),max(salt,marks*0.74));
	// The visible iris is clipped by the two lids within the skin itself.
	float eye_t=clamp((u-0.197)/0.086,0.,1.);
	float lid_span=sin(3.141592*eye_t);
	float eye_y=mix(0.235,0.105,eye_t)-0.056*lid_span;
	float above=flank-eye_y;
	float lid_mask=smoothstep(0.,0.18,lid_span);
	float brow=exp(-pow(abs(above-0.067)/0.053,2.))*lid_span;
	float fold=exp(-pow(abs(above-0.132)/0.022,2.))*lid_span;
	skin*=1.+0.44*brow-0.24*fold;
	float opening=(1.-smoothstep(0.014*lid_span,0.047*lid_span+0.005,abs(above)))*lid_mask;
	float iris=(1.-smoothstep(0.04,0.16,abs(eye_t-0.43)))*smoothstep(-0.052,0.006,-above);
	skin=mix(skin,mix(vec3(0.005,0.009,0.018),vec3(0.084,0.125,0.145),iris),opening);
	float lower_lid=exp(-pow(abs(above+0.055*lid_span+0.014)/0.016,2.))*lid_span;
	skin+=vec3(0.037,0.053,0.071)*lower_lid;
	float trickle_t=clamp((0.096-flank)/0.19,0.,1.);
	float trail=(1.-smoothstep(0.00035,0.0018,abs(u-0.268-0.007*trickle_t)))
		*sin(3.141592*trickle_t);
	skin+=vec3(0.035,0.053,0.078)*trail;
	float light=0.;
	for(int i=0;i<3;i++){
		float t=(u-0.038)/(0.332+0.017*float(i));
		float target=jaw_y-0.08-(0.15+0.15*float(i))*sin(1.57*clamp(t,0.,1.));
		float band=(1.-smoothstep(0.017,0.029,abs(flank-target))) * smoothstep(0.,0.045,t)*(1.-smoothstep(0.80,1.,t));
		float charge=smoothstep(float(i)*0.24,float(i)*0.24+0.32,song);
		light=max(light,band*(0.22+charge*1.55));
	}
	ALBEDO=skin+vec3(0.10,0.36,0.55)*min(1.,light);
	EMISSION=skin*(0.12+0.13*belly)+vec3(0.08,0.55,0.94)*light*(0.77+0.23*grain);
	SPECULAR=0.48;
	ROUGHNESS=mix(0.57,0.36,grain*0.44+min(1.,light)*0.48);
}
