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
    /** Derived normalized fields; raw text/desc above are never overwritten. */
    public String normText;
    public String normDesc;
    public String stableSig;
    public String legacySig;
    public boolean tapBlocked;
    public boolean blocked;
}
