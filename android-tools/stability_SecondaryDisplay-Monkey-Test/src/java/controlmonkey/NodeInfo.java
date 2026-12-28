package controlmonkey;

/** Snapshot of one accessibility node collected from the secondary display tree. */
public class NodeInfo {
    public String cls;
    public String text;
    public String desc;
    public String rid;
    public Bounds bounds;
    public boolean clickable;
    public boolean scrollable;
    public boolean visible;
    public String sig;
}
