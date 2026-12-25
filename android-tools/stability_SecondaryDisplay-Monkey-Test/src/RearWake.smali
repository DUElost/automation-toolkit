.class public LRearWake;
.super Ljava/lang/Object;

# direct methods
.method public constructor <init>()V
    .registers 1
    invoke-direct {p0}, Ljava/lang/Object;-><init>()V
    return-void
.end method

.method public static main([Ljava/lang/String;)V
    .registers 8
    invoke-static {}, Landroid/os/Looper;->prepareMainLooper()V
    invoke-static {}, Landroid/app/ActivityThread;->systemMain()Landroid/app/ActivityThread;
    move-result-object v0
    invoke-virtual {v0}, Landroid/app/ActivityThread;->getSystemContext()Landroid/app/ContextImpl;
    move-result-object v2
    check-cast v2, Landroid/content/Context;
    new-instance v3, Landroid/view/KeyEvent;
    const/4 v4, 0x0
    const/16 v5, 0x31
    invoke-direct {v3, v4, v5}, Landroid/view/KeyEvent;-><init>(II)V
    new-instance v4, Landroid/content/Intent;
    const-string v5, "com.android.externaldisplay.action.REAR_GESTURE_KEY"
    invoke-direct {v4, v5}, Landroid/content/Intent;-><init>(Ljava/lang/String;)V
    const-string v5, "android.intent.extra.KEY_EVENT"
    invoke-virtual {v4, v5, v3}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Landroid/os/Parcelable;)Landroid/content/Intent;
    const v5, 0x11000000
    invoke-virtual {v4, v5}, Landroid/content/Intent;->addFlags(I)Landroid/content/Intent;
    new-instance v5, Landroid/content/ComponentName;
    const-string v6, "com.android.externaldisplay"
    const-string v7, "com.android.externaldisplay.secondary.RearGestureKeyReceiver"
    invoke-direct {v5, v6, v7}, Landroid/content/ComponentName;-><init>(Ljava/lang/String;Ljava/lang/String;)V
    invoke-virtual {v4, v5}, Landroid/content/Intent;->setComponent(Landroid/content/ComponentName;)Landroid/content/Intent;
    invoke-virtual {v2, v4}, Landroid/content/Context;->sendBroadcast(Landroid/content/Intent;)V
    return-void
.end method
