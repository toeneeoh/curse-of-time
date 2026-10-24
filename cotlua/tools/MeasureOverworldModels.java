// Export Stand-pose geometry, including skeletal transforms, for terrain layout.
// javac -cp "<RMS>/lib/*" -d output/terrain-audit cotlua/tools/MeasureOverworldModels.java
// java -Djava.awt.headless=true -cp "<RMS>/lib/*;output/terrain-audit" MeasureOverworldModels <map> <output.json>
import java.io.*;
import java.util.*;
import com.hiveworkshop.wc3.mdl.*;
import com.hiveworkshop.wc3.gui.modelviewer.AnimatedRenderEnvironment;
import com.hiveworkshop.wc3.gui.animedit.BasicTimeBoundProvider;

public class MeasureOverworldModels {
    static Map<IdObject,double[]> matrices = new IdentityHashMap<>();
    static double[] mul(double[] a, double[] b) {
        double[] o=new double[16];
        for(int y=0;y<4;y++) for(int x=0;x<4;x++) for(int i=0;i<4;i++) o[y*4+x]+=a[y*4+i]*b[i*4+x];
        return o;
    }
    static double[] point(double[] m,double x,double y,double z) {
        return new double[]{m[0]*x+m[1]*y+m[2]*z+m[3],m[4]*x+m[5]*y+m[6]*z+m[7],m[8]*x+m[9]*y+m[10]*z+m[11]};
    }
    static double[] matrix(IdObject n,AnimatedRenderEnvironment env) {
        if(matrices.containsKey(n)) return matrices.get(n);
        Vertex p=n.getPivotPoint(),t=n.getRenderTranslation(env),s=n.getRenderScale(env);
        QuaternionRotation q=n.getRenderRotation(env);
        if(t==null)t=new Vertex(0,0,0); if(s==null)s=new Vertex(1,1,1); if(q==null)q=new QuaternionRotation(0,0,0,1);
        double x=q.a,y=q.b,z=q.c,w=q.d;
        double[] m={(1-2*y*y-2*z*z)*s.x,(2*x*y-2*z*w)*s.y,(2*x*z+2*y*w)*s.z,0,
            (2*x*y+2*z*w)*s.x,(1-2*x*x-2*z*z)*s.y,(2*y*z-2*x*w)*s.z,0,
            (2*x*z-2*y*w)*s.x,(2*y*z+2*x*w)*s.y,(1-2*x*x-2*y*y)*s.z,0,0,0,0,1};
        m[3]=t.x+p.x-m[0]*p.x-m[1]*p.y-m[2]*p.z;
        m[7]=t.y+p.y-m[4]*p.x-m[5]*p.y-m[6]*p.z;
        m[11]=t.z+p.z-m[8]*p.x-m[9]*p.y-m[10]*p.z;
        if(n.getParent()!=null)m=mul(matrix(n.getParent(),env),m);
        matrices.put(n,m);return m;
    }
    static double[] skin(GeosetVertex v,AnimatedRenderEnvironment env) {
        if(v.getLinks().isEmpty())return new double[]{v.x,v.y,v.z};
        double[] r=new double[3];double total=0;
        for(GeosetVertexBoneLink l:v.getLinks()) {
            double[] p=point(matrix(l.bone,env),v.x,v.y,v.z);total+=l.weight;
            for(int i=0;i<3;i++)r[i]+=p[i]*l.weight;
        }
        for(int i=0;i<3;i++)r[i]/=total;return r;
    }
    public static void main(String[] args)throws Exception {
        String[] names={"NorthrendWall","WoodWall135","Barrens Large Rock","Good Tent","MedMines","LumberMill",
            "Crate","ConjuringTower","DragonmawBannerHQ","Firelands_Mainbridge_Complete","Firelands_Raid_Ragnaros_Platform_Phase0",
            "TWcolumn2E4DoubleE","draenei_Floor1","draenei_Floor2","blackwingdescent_lava_round_room_02_2"};
        try(PrintWriter out=new PrintWriter(new File(args[1]),"UTF-8")) {
            out.print("{");boolean firstModel=true;
            for(String name:names) {
                matrices.clear();EditableModel model=EditableModel.read(new File(args[0]+"/war3mapImported/"+name+".mdx"));
                Animation stand=model.findAnimByName("Stand");
                if(stand==null && !model.getAnims().isEmpty())throw new Exception("No Stand: "+name);
                AnimatedRenderEnvironment env=new AnimatedRenderEnvironment(){
                    public int getAnimationTime(){return 0;}
                    public BasicTimeBoundProvider getCurrentAnimation(){return stand;}
                    public int getGlobalSeqTime(int length){return 0;}
                };
                if(!firstModel)out.print(",");firstModel=false;out.print("\""+name+"\":{\"triangles\":[");
                boolean first=true;
                for(Geoset geo:model.getGeosets()) {
                    GeosetAnim ga=model.getGeosetAnimOfGeoset(geo);
                    if(ga!=null && ga.getRenderVisibility(env)<.01)continue;
                    boolean visible=false;
                    for(Layer layer:geo.getMaterial().getLayers())if(layer.getRenderVisibility(env)>.01)visible=true;
                    if(!visible)continue;
                    for(Triangle tri:geo.getTriangles()) {
                        if(!first)out.print(",");first=false;
                        out.print("["+model.getMaterials().indexOf(geo.getMaterial()));
                        for(int i=0;i<3;i++)for(double value:skin(tri.get(i),env))out.printf(Locale.ROOT,",%.4f",value);
                        out.print("]");
                    }
                }
                out.print("]}");System.out.println("Measured Stand: "+name);
            }
            out.println("}");
        }
    }
}
