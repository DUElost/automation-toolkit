.class public LA11yProbe2;
.super Ljava/lang/Object;

.method public constructor <init>()V
    .registers 1
    invoke-direct {p0}, Ljava/lang/Object;-><init>()V
    return-void
.end method

.method private static p(Ljava/lang/String;Ljava/lang/String;)V
    .registers 4
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    new-instance v1, Ljava/lang/StringBuilder;
    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V
    invoke-virtual {v1, p0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1, p1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    invoke-virtual {v0, v2}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    return-void
.end method

.method private static pInt(Ljava/lang/String;I)V
    .registers 4
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    new-instance v1, Ljava/lang/StringBuilder;
    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V
    invoke-virtual {v1, p0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1, p1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    invoke-virtual {v0, v2}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    return-void
.end method

.method private static dumpTree(Landroid/view/accessibility/AccessibilityNodeInfo;I)V
    .registers 12
    if-nez p0, :cond_4
    return-void
    :cond_4
    const/16 v0, 0x12
    if-le p1, v0, :cond_a
    return-void
    :cond_a
    new-instance v1, Ljava/lang/StringBuilder;
    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V
    const-string v2, "  "
    const/4 v3, 0x0
    :goto_ind
    if-ge v3, p1, :ind_done
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    add-int/lit8 v3, v3, 0x1
    goto :goto_ind
    :ind_done
    const-string v2, "node pkg="
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getPackageName()Ljava/lang/CharSequence;
    move-result-object v2
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/CharSequence;)Ljava/lang/StringBuilder;
    const-string v2, " class="
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getClassName()Ljava/lang/CharSequence;
    move-result-object v2
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/CharSequence;)Ljava/lang/StringBuilder;
    const-string v2, " text="
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getText()Ljava/lang/CharSequence;
    move-result-object v2
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/CharSequence;)Ljava/lang/StringBuilder;
    const-string v2, " desc="
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getContentDescription()Ljava/lang/CharSequence;
    move-result-object v2
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/CharSequence;)Ljava/lang/StringBuilder;
    const-string v2, " click="
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isClickable()Z
    move-result v2
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v2, " kids="
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getChildCount()I
    move-result v2
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v2, " bounds="
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    new-instance v2, Landroid/graphics/Rect;
    invoke-direct {v2}, Landroid/graphics/Rect;-><init>()V
    invoke-virtual {p0, v2}, Landroid/view/accessibility/AccessibilityNodeInfo;->getBoundsInScreen(Landroid/graphics/Rect;)V
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    sget-object v3, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {v3, v2}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    const/4 v4, 0x0
    :goto_child
    invoke-virtual {p0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getChildCount()I
    move-result v5
    if-ge v4, v5, :child_done
    invoke-virtual {p0, v4}, Landroid/view/accessibility/AccessibilityNodeInfo;->getChild(I)Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v6
    add-int/lit8 v7, p1, 0x1
    invoke-static {v6, v7}, LA11yProbe2;->dumpTree(Landroid/view/accessibility/AccessibilityNodeInfo;I)V
    add-int/lit8 v4, v4, 0x1
    goto :goto_child
    :child_done
    return-void
.end method

.method private static dumpWindow(ILandroid/view/accessibility/AccessibilityWindowInfo;)V
    .registers 10
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "WINDOW display="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, p0}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " type="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p1}, Landroid/view/accessibility/AccessibilityWindowInfo;->getType()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " title="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p1}, Landroid/view/accessibility/AccessibilityWindowInfo;->getTitle()Ljava/lang/CharSequence;
    move-result-object v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/CharSequence;)Ljava/lang/StringBuilder;
    const-string v1, " focused="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p1}, Landroid/view/accessibility/AccessibilityWindowInfo;->isFocused()Z
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v1, " active="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {p1}, Landroid/view/accessibility/AccessibilityWindowInfo;->isActive()Z
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    sget-object v2, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {v2, v1}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    invoke-virtual {p1}, Landroid/view/accessibility/AccessibilityWindowInfo;->getRoot()Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v1
    const/4 v2, 0x1
    invoke-static {v1, v2}, LA11yProbe2;->dumpTree(Landroid/view/accessibility/AccessibilityNodeInfo;I)V
    return-void
.end method

.method public static main([Ljava/lang/String;)V
    .registers 16
    invoke-static {}, Landroid/os/Looper;->prepareMainLooper()V
    new-instance v0, Landroid/os/HandlerThread;
    const-string v1, "A11yProbe2"
    invoke-direct {v0, v1}, Landroid/os/HandlerThread;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0}, Landroid/os/HandlerThread;->start()V
    invoke-virtual {v0}, Landroid/os/HandlerThread;->getLooper()Landroid/os/Looper;
    move-result-object v1
    new-instance v2, Landroid/app/UiAutomationConnection;
    invoke-direct {v2}, Landroid/app/UiAutomationConnection;-><init>()V
    new-instance v3, Landroid/app/UiAutomation;
    invoke-direct {v3, v1, v2}, Landroid/app/UiAutomation;-><init>(Landroid/os/Looper;Landroid/app/IUiAutomationConnection;)V
    invoke-virtual {v3}, Landroid/app/UiAutomation;->connect()V
    const-wide/16 v4, 0x7d0
    invoke-static {v4, v5}, Ljava/lang/Thread;->sleep(J)V
    invoke-virtual {v3}, Landroid/app/UiAutomation;->getServiceInfo()Landroid/accessibilityservice/AccessibilityServiceInfo;
    move-result-object v4
    iget v5, v4, Landroid/accessibilityservice/AccessibilityServiceInfo;->flags:I
    const-string v6, "flags.before="
    invoke-static {v6, v5}, LA11yProbe2;->pInt(Ljava/lang/String;I)V
    or-int/lit8 v5, v5, 0x42
    iput v5, v4, Landroid/accessibilityservice/AccessibilityServiceInfo;->flags:I
    invoke-virtual {v3, v4}, Landroid/app/UiAutomation;->setServiceInfo(Landroid/accessibilityservice/AccessibilityServiceInfo;)V
    const-wide/16 v4, 0x7d0
    invoke-static {v4, v5}, Ljava/lang/Thread;->sleep(J)V
    invoke-virtual {v3}, Landroid/app/UiAutomation;->getServiceInfo()Landroid/accessibilityservice/AccessibilityServiceInfo;
    move-result-object v4
    iget v5, v4, Landroid/accessibilityservice/AccessibilityServiceInfo;->flags:I
    const-string v6, "flags.after="
    invoke-static {v6, v5}, LA11yProbe2;->pInt(Ljava/lang/String;I)V
    invoke-virtual {v3}, Landroid/app/UiAutomation;->getRootInActiveWindow()Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v4
    const-string v5, "ACTIVE_ROOT"
    const-string v6, ""
    invoke-static {v5, v6}, LA11yProbe2;->p(Ljava/lang/String;Ljava/lang/String;)V
    const/4 v5, 0x1
    invoke-static {v4, v5}, LA11yProbe2;->dumpTree(Landroid/view/accessibility/AccessibilityNodeInfo;I)V
    invoke-virtual {v3}, Landroid/app/UiAutomation;->getWindowsOnAllDisplays()Landroid/util/SparseArray;
    move-result-object v4
    invoke-virtual {v4}, Landroid/util/SparseArray;->size()I
    move-result v5
    const-string v6, "allDisplays.size="
    invoke-static {v6, v5}, LA11yProbe2;->pInt(Ljava/lang/String;I)V
    const/4 v6, 0x0
    :goto_loop
    if-ge v6, v5, :loop_done
    invoke-virtual {v4, v6}, Landroid/util/SparseArray;->keyAt(I)I
    move-result v7
    invoke-virtual {v4, v6}, Landroid/util/SparseArray;->valueAt(I)Ljava/lang/Object;
    move-result-object v8
    check-cast v8, Ljava/util/List;
    invoke-interface {v8}, Ljava/util/List;->size()I
    move-result v9
    const-string v10, "  displayKey="
    invoke-static {v10, v7}, LA11yProbe2;->pInt(Ljava/lang/String;I)V
    const-string v10, "  windows="
    invoke-static {v10, v9}, LA11yProbe2;->pInt(Ljava/lang/String;I)V
    const/4 v10, 0x0
    :goto_wloop
    if-ge v10, v9, :wloop_done
    invoke-interface {v8, v10}, Ljava/util/List;->get(I)Ljava/lang/Object;
    move-result-object v11
    check-cast v11, Landroid/view/accessibility/AccessibilityWindowInfo;
    invoke-static {v7, v11}, LA11yProbe2;->dumpWindow(ILandroid/view/accessibility/AccessibilityWindowInfo;)V
    add-int/lit8 v10, v10, 0x1
    goto :goto_wloop
    :wloop_done
    add-int/lit8 v6, v6, 0x1
    goto :goto_loop
    :loop_done
    :goto_exit
    const/4 v0, 0x0
    invoke-static {v0}, Ljava/lang/System;->exit(I)V
    return-void
.end method
