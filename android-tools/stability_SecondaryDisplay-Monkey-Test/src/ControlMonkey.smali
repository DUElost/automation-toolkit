.class public LControlMonkey;
.super Ljava/lang/Object;

.field private static sUi:Landroid/app/UiAutomation;
.field private static sRandom:Ljava/util/Random;
.field private static sVisited:Ljava/util/HashMap;
.field private static sThrottleMs:J
.field private static sRuntimeMs:J
.field private static sSeed:J
.field private static sStartTime:J
.field private static sMaxSteps:I
.field private static sGesturePct:I
.field private static sMaxDepth:I
.field private static sStepsDone:I
.field private static sInjectedOk:I
.field private static sInjectedFail:I
.field private static sEmptyTree:I
.field private static sRewakes:I
.field private static sPages:Ljava/util/HashMap;
.field private static sPageLabels:Ljava/util/ArrayList;
.field private static sTried:Ljava/util/HashMap;
.field private static sLastPage:Ljava/lang/String;
.field private static sSamePageStreak:I
.field private static sCurPageId:I
.field private static sFocused:Z
.field private static sLastLabel:Ljava/lang/String;
.field private static sLastTarget:Ljava/lang/String;
.field private static sLastOk:I
.field private static sGestureSeq:I
.field private static sUseFastbot:Z
.field private static sHardResets:I
.field private static sWakeCtx:Landroid/content/Context;
.field private static sThrVisit:I
.field private static sThrTried:I
.field private static sThrScrollPct:I
.field private static sSatSteps:I
.field private static sPageBudget:I
.field private static sWinCount:I
.field private static sRootPkg:Ljava/lang/String;
.field private static sDlgSig:Ljava/lang/String;
.field private static sDlgCount:I
.field private static sDialogs:I
.field private static sDlgSeen:Ljava/util/HashSet;
.field private static sDlgLog:Ljava/lang/StringBuilder;
.field private static sDlgLogN:I
.field private static sCurStep:I
.field private static sKwAllow:[Ljava/lang/String;
.field private static sKwWait:[Ljava/lang/String;
.field private static sKwClose:[Ljava/lang/String;
.field private static sKwCancel:[Ljava/lang/String;
.field private static sKwOk:[Ljava/lang/String;
.field private static sPgSteps:[I
.field private static sPgLastNew:[I
.field private static sPgEnter:[I
.field private static sPgDone:[I
.field private static sPgUntried:[I
.field private static sPageMode:I
.field private static sSatEscapes:I
.field private static sEscapes:I
.field private static sAdapts:I
.field private static sBaseVisit:I
.field private static sBaseTried:I
.field private static sBaseScrollPct:I
.field private static sPrevVisitedSize:I
.field private static sLastActPageId:I
.field private static sLogPage:I
.field private static sLogMode:I
.field private static sCurStableKey:Ljava/lang/String;
.field private static sPendingSrc:Ljava/lang/String;
.field private static sPendingKind:Ljava/lang/String;
.field private static sPendingTarget:Ljava/lang/String;
.field private static sLastTargetKey:Ljava/lang/String;
.field private static sTrans:Ljava/util/HashMap;
.field private static sTransTried:Ljava/util/HashSet;
.field private static sReplays:I
.field private static sReplayOn:Z
.field private static sReplayLoad:Z
.field private static sReplayPage:Ljava/lang/String;
.field private static sReplayCnt:I

# ---------------------------------------------------------------- helpers

.method private static p(Ljava/lang/String;)V
    .registers 2
    sget-object v0, Ljava/lang/System;->out:Ljava/io/PrintStream;
    invoke-virtual {v0, p0}, Ljava/io/PrintStream;->println(Ljava/lang/String;)V
    return-void
.end method

.method private static cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    .registers 2
    if-nez p0, :cond_7
    const-string v0, ""
    return-object v0
    :cond_7
    invoke-interface {p0}, Ljava/lang/CharSequence;->toString()Ljava/lang/String;
    move-result-object v0
    return-object v0
.end method

.method private static norm(Ljava/lang/String;)Ljava/lang/String;
    .registers 6
    if-eqz p0, :null
    invoke-virtual {p0}, Ljava/lang/String;->length()I
    move-result v0
    if-lez v0, :null
    const/4 v1, 0x0
    :loop
    if-ge v1, v0, :endloop
    invoke-virtual {p0, v1}, Ljava/lang/String;->charAt(I)C
    move-result v2
    const/16 v3, 0x30
    if-lt v2, v3, :notdigit
    const/16 v3, 0x39
    if-gt v2, v3, :notdigit
    goto :next
    :notdigit
    const/16 v3, 0x3a
    if-eq v2, v3, :next
    const/16 v3, 0x20
    if-eq v2, v3, :next
    const/16 v3, 0x2e
    if-eq v2, v3, :next
    return-object p0
    :next
    add-int/lit8 v1, v1, 0x1
    goto :loop
    :endloop
    const-string v4, "#num"
    return-object v4
    :null
    const-string v4, ""
    return-object v4
.end method

# ---------------------------------------------------------------- tree

.method private static collectNodes(Landroid/view/accessibility/AccessibilityNodeInfo;ILjava/util/ArrayList;)V
    .registers 20
    move-object/from16 v5, p0
    move/from16 v6, p1
    move-object/from16 v7, p2
    if-eqz v5, :ret
    sget v0, LControlMonkey;->sMaxDepth:I
    if-gt v6, v0, :ret
    new-instance v0, Landroid/graphics/Rect;
    invoke-direct {v0}, Landroid/graphics/Rect;-><init>()V
    invoke-virtual {v5, v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getBoundsInScreen(Landroid/graphics/Rect;)V
    invoke-virtual {v0}, Landroid/graphics/Rect;->width()I
    move-result v1
    if-lez v1, :children
    invoke-virtual {v0}, Landroid/graphics/Rect;->height()I
    move-result v1
    if-lez v1, :children
    new-instance v1, LNodeInfo;
    invoke-direct {v1}, LNodeInfo;-><init>()V
    invoke-virtual {v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->getClassName()Ljava/lang/CharSequence;
    move-result-object v2
    invoke-static {v2}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v2
    iput-object v2, v1, LNodeInfo;->cls:Ljava/lang/String;
    invoke-virtual {v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->getText()Ljava/lang/CharSequence;
    move-result-object v2
    invoke-static {v2}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v2
    invoke-static {v2}, LControlMonkey;->norm(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v2
    iput-object v2, v1, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->getContentDescription()Ljava/lang/CharSequence;
    move-result-object v2
    invoke-static {v2}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v2
    iput-object v2, v1, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->getViewIdResourceName()Ljava/lang/String;
    move-result-object v2
    if-nez v2, :ridok
    const-string v2, ""
    :ridok
    iput-object v2, v1, LNodeInfo;->rid:Ljava/lang/String;
    iput-object v0, v1, LNodeInfo;->bounds:Landroid/graphics/Rect;
    invoke-virtual {v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->isClickable()Z
    move-result v2
    iput-boolean v2, v1, LNodeInfo;->clickable:Z
    invoke-virtual {v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->isScrollable()Z
    move-result v2
    iput-boolean v2, v1, LNodeInfo;->scrollable:Z
    const/4 v2, 0x1
    iput-boolean v2, v1, LNodeInfo;->visible:Z
    new-instance v2, Ljava/lang/StringBuilder;
    invoke-direct {v2}, Ljava/lang/StringBuilder;-><init>()V
    iget-object v3, v1, LNodeInfo;->cls:Ljava/lang/String;
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v3, "#"
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v3, v1, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v3, "#"
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v3, v1, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v3, "#"
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v3, v1, LNodeInfo;->rid:Ljava/lang/String;
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    iput-object v2, v1, LNodeInfo;->sig:Ljava/lang/String;
    invoke-virtual {v7, v1}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z
    :children
    invoke-virtual {v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->getChildCount()I
    move-result v0
    const/4 v1, 0x0
    :cloop
    if-ge v1, v0, :ret
    invoke-virtual {v5, v1}, Landroid/view/accessibility/AccessibilityNodeInfo;->getChild(I)Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v2
    add-int/lit8 v3, v6, 0x1
    invoke-static {v2, v3, v7}, LControlMonkey;->collectNodes(Landroid/view/accessibility/AccessibilityNodeInfo;ILjava/util/ArrayList;)V
    add-int/lit8 v1, v1, 0x1
    goto :cloop
    :ret
    return-void
.end method

.method private static isCandidate(LNodeInfo;)Z
    .registers 3
    iget-object v0, p0, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v0}, Ljava/lang/String;->length()I
    move-result v0
    if-gtz v0, :t
    iget-object v0, p0, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v0}, Ljava/lang/String;->length()I
    move-result v0
    if-gtz v0, :t
    iget-boolean v0, p0, LNodeInfo;->clickable:Z
    if-nez v0, :t
    iget-boolean v0, p0, LNodeInfo;->scrollable:Z
    if-nez v0, :t
    const/4 v0, 0x0
    return v0
    :t
    const/4 v0, 0x1
    return v0
.end method

.method private static visitCount(LNodeInfo;)I
    .registers 4
    sget-object v0, LControlMonkey;->sVisited:Ljava/util/HashMap;
    iget-object v1, p0, LNodeInfo;->sig:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/util/HashMap;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v1
    if-eqz v1, :null
    check-cast v1, Ljava/lang/Integer;
    invoke-virtual {v1}, Ljava/lang/Integer;->intValue()I
    move-result v2
    return v2
    :null
    const/4 v2, 0x0
    return v2
.end method

.method private static weight(LNodeInfo;)I
    .registers 6
    const/16 v0, 0xa
    iget-boolean v1, p0, LNodeInfo;->clickable:Z
    if-eqz v1, :c1
    add-int/lit8 v0, v0, 0x8
    :c1
    iget-boolean v1, p0, LNodeInfo;->scrollable:Z
    if-eqz v1, :c2
    add-int/lit8 v0, v0, 0x3
    :c2
    iget-object v1, p0, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v1}, Ljava/lang/String;->length()I
    move-result v1
    if-lez v1, :c3
    add-int/lit8 v0, v0, 0x4
    goto :c4
    :c3
    iget-object v1, p0, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v1}, Ljava/lang/String;->length()I
    move-result v1
    if-lez v1, :c4
    add-int/lit8 v0, v0, 0x4
    :c4
    invoke-static {p0}, LControlMonkey;->triedElem(LNodeInfo;)I
    move-result v1
    if-nez v1, :tried_nz
    add-int/lit8 v0, v0, 0x8
    return v0
    :tried_nz
    mul-int/lit8 v1, v1, 0x3
    sub-int v0, v0, v1
    if-gtz v0, :tried_ok
    const/4 v0, 0x1
    :tried_ok
    return v0
.end method

.method private static pickCandidate(Ljava/util/ArrayList;)LNodeInfo;
    .registers 12
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    const/4 v2, 0x0
    :l1
    if-ge v2, v0, :l1_end
    invoke-virtual {p0, v2}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v3
    check-cast v3, LNodeInfo;
    invoke-static {v3}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v4
    if-eqz v4, :n1
    invoke-static {v3}, LControlMonkey;->visitCount(LNodeInfo;)I
    move-result v5
    invoke-static {v3}, LControlMonkey;->weight(LNodeInfo;)I
    move-result v6
    mul-int/lit8 v7, v5, 0x3
    sub-int v6, v6, v7
    if-gtz v6, :w1add
    const/4 v6, 0x1
    :w1add
    add-int/2addr v1, v6
    :n1
    add-int/lit8 v2, v2, 0x1
    goto :l1
    :l1_end
    if-lez v1, :none
    sget-object v7, LControlMonkey;->sRandom:Ljava/util/Random;
    invoke-virtual {v7, v1}, Ljava/util/Random;->nextInt(I)I
    move-result v8
    const/4 v9, 0x0
    const/4 v2, 0x0
    :l2
    if-ge v2, v0, :l2_end
    invoke-virtual {p0, v2}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v3
    check-cast v3, LNodeInfo;
    invoke-static {v3}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v4
    if-eqz v4, :n2
    invoke-static {v3}, LControlMonkey;->visitCount(LNodeInfo;)I
    move-result v5
    invoke-static {v3}, LControlMonkey;->weight(LNodeInfo;)I
    move-result v6
    mul-int/lit8 v7, v5, 0x3
    sub-int v6, v6, v7
    if-gtz v6, :w2ok
    const/4 v6, 0x1
    :w2ok
    add-int/2addr v9, v6
    if-lt v8, v9, :found
    :n2
    add-int/lit8 v2, v2, 0x1
    goto :l2
    :found
    return-object v3
    :l2_end
    :none
    const/4 v3, 0x0
    return-object v3
.end method

.method private static markVisited(LNodeInfo;)V
    .registers 5
    sget-object v0, LControlMonkey;->sVisited:Ljava/util/HashMap;
    iget-object v1, p0, LNodeInfo;->sig:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/util/HashMap;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v2
    if-eqz v2, :new
    check-cast v2, Ljava/lang/Integer;
    invoke-virtual {v2}, Ljava/lang/Integer;->intValue()I
    move-result v3
    add-int/lit8 v3, v3, 0x1
    invoke-static {v3}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v3
    invoke-virtual {v0, v1, v3}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
    :new
    const/4 v3, 0x1
    invoke-static {v3}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v3
    invoke-virtual {v0, v1, v3}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
.end method

# ---------------------------------------------------------------- input injection

# (long downTime, long eventTime, int action, float x, float y) -> MotionEvent(displayId=2)
.method private static makeEvent(JJIFF)Landroid/view/MotionEvent;
    .registers 24
    move-wide/from16 v0, v17
    move-wide/from16 v2, v19
    move/from16 v4, v21
    const/4 v5, 0x1
    new-array v6, v5, [Landroid/view/MotionEvent$PointerProperties;
    new-instance v8, Landroid/view/MotionEvent$PointerProperties;
    invoke-direct {v8}, Landroid/view/MotionEvent$PointerProperties;-><init>()V
    const/4 v9, 0x0
    iput v9, v8, Landroid/view/MotionEvent$PointerProperties;->id:I
    aput-object v8, v6, v9
    new-array v7, v5, [Landroid/view/MotionEvent$PointerCoords;
    new-instance v8, Landroid/view/MotionEvent$PointerCoords;
    invoke-direct {v8}, Landroid/view/MotionEvent$PointerCoords;-><init>()V
    move/from16 v9, v22
    iput v9, v8, Landroid/view/MotionEvent$PointerCoords;->x:F
    move/from16 v10, v23
    iput v10, v8, Landroid/view/MotionEvent$PointerCoords;->y:F
    const/4 v9, 0x0
    aput-object v8, v7, v9
    const/4 v8, 0x0
    const/4 v9, 0x0
    const/high16 v10, 0x3f800000
    const/high16 v11, 0x3f800000
    const/4 v12, 0x0
    const/4 v13, 0x0
    const/16 v14, 0x1002
    const/16 v15, 0x2
    const/16 v16, 0x0
    invoke-static/range {v0 .. v16}, Landroid/view/MotionEvent;->obtain(JJII[Landroid/view/MotionEvent$PointerProperties;[Landroid/view/MotionEvent$PointerCoords;IIFFIIIII)Landroid/view/MotionEvent;
    move-result-object v0
    return-object v0
.end method

.method private static injectEvent(Landroid/view/MotionEvent;)Z
    .registers 5
    invoke-static {}, Landroid/hardware/input/InputManagerGlobal;->getInstance()Landroid/hardware/input/InputManagerGlobal;
    move-result-object v0
    const/4 v1, 0x1
    invoke-virtual {v0, p0, v1}, Landroid/hardware/input/InputManagerGlobal;->injectInputEvent(Landroid/view/InputEvent;I)Z
    move-result v2
    return v2
.end method

.method private static tap(II)Z
    .registers 14
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v0
    move-wide v2, v0
    const/4 v4, 0x0
    int-to-float v5, p0
    int-to-float v6, p1
    invoke-static/range {v0 .. v6}, LControlMonkey;->makeEvent(JJIFF)Landroid/view/MotionEvent;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->injectEvent(Landroid/view/MotionEvent;)Z
    move-result v8
    const-wide/16 v9, 0x28
    invoke-static {v9, v10}, Landroid/os/SystemClock;->sleep(J)V
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v2
    const/4 v4, 0x1
    int-to-float v5, p0
    int-to-float v6, p1
    invoke-static/range {v0 .. v6}, LControlMonkey;->makeEvent(JJIFF)Landroid/view/MotionEvent;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->injectEvent(Landroid/view/MotionEvent;)Z
    move-result v7
    and-int v11, v8, v7
    return v11
.end method

.method private static swipe(IIIIII)Z
    .registers 26
    move/from16 v16, v20
    move/from16 v17, v21
    move/from16 v18, v22
    move/from16 v19, v23
    move/from16 v14, v24
    move/from16 v15, v25
    if-lez v14, :fail_pre
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v0
    div-int v8, v15, v14
    if-lez v8, :ss_fix
    goto :ss_done
    :ss_fix
    const/4 v8, 0x1
    :ss_done
    const/4 v13, 0x1
    const/4 v4, 0x0
    move/from16 v9, v16
    int-to-float v5, v9
    move/from16 v9, v17
    int-to-float v6, v9
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v2
    invoke-static/range {v0 .. v6}, LControlMonkey;->makeEvent(JJIFF)Landroid/view/MotionEvent;
    move-result-object v11
    invoke-static {v11}, LControlMonkey;->injectEvent(Landroid/view/MotionEvent;)Z
    move-result v12
    and-int/2addr v13, v12
    const/4 v7, 0x1
    :loop
    if-gt v7, v14, :loop_end
    sub-int v9, v18, v16
    mul-int v9, v9, v7
    div-int v9, v9, v14
    add-int v9, v9, v16
    sub-int v10, v19, v17
    mul-int v10, v10, v7
    div-int v10, v10, v14
    add-int v10, v10, v17
    const/4 v4, 0x2
    if-ne v7, v14, :not_up
    const/4 v4, 0x1
    :not_up
    int-to-float v5, v9
    int-to-float v6, v10
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v2
    invoke-static/range {v0 .. v6}, LControlMonkey;->makeEvent(JJIFF)Landroid/view/MotionEvent;
    move-result-object v11
    invoke-static {v11}, LControlMonkey;->injectEvent(Landroid/view/MotionEvent;)Z
    move-result v12
    and-int/2addr v13, v12
    int-to-long v2, v8
    invoke-static {v2, v3}, Landroid/os/SystemClock;->sleep(J)V
    add-int/lit8 v7, v7, 0x1
    goto :loop
    :loop_end
    return v13
    :fail_pre
    const/4 v13, 0x0
    return v13
.end method

# ---------------------------------------------------------------- node / gesture actions

.method private static tapNode(LNodeInfo;)Z
    .registers 12
    iget-object v0, p0, LNodeInfo;->bounds:Landroid/graphics/Rect;
    invoke-virtual {v0}, Landroid/graphics/Rect;->width()I
    move-result v1
    invoke-virtual {v0}, Landroid/graphics/Rect;->height()I
    move-result v2
    div-int/lit8 v3, v1, 0x8
    div-int/lit8 v4, v2, 0x8
    iget v5, v0, Landroid/graphics/Rect;->left:I
    add-int/2addr v5, v3
    iget v6, v0, Landroid/graphics/Rect;->right:I
    sub-int/2addr v6, v3
    if-gt v6, v5, :xok
    move v6, v5
    :xok
    sub-int v7, v6, v5
    if-lez v7, :xdone
    sget-object v8, LControlMonkey;->sRandom:Ljava/util/Random;
    invoke-virtual {v8, v7}, Ljava/util/Random;->nextInt(I)I
    move-result v9
    add-int/2addr v5, v9
    :xdone
    iget v6, v0, Landroid/graphics/Rect;->top:I
    add-int/2addr v6, v4
    iget v7, v0, Landroid/graphics/Rect;->bottom:I
    sub-int/2addr v7, v4
    if-gt v7, v6, :yok
    move v7, v6
    :yok
    sub-int v8, v7, v6
    if-lez v8, :ydone
    sget-object v9, LControlMonkey;->sRandom:Ljava/util/Random;
    invoke-virtual {v9, v8}, Ljava/util/Random;->nextInt(I)I
    move-result v10
    add-int/2addr v6, v10
    :ydone
    invoke-static {v5, v6}, LControlMonkey;->tap(II)Z
    move-result v8
    return v8
.end method

.method private static swipeInNode(LNodeInfo;)Z
    .registers 16
    iget-object v0, p0, LNodeInfo;->bounds:Landroid/graphics/Rect;
    invoke-virtual {v0}, Landroid/graphics/Rect;->width()I
    move-result v1
    div-int/lit8 v1, v1, 0x2
    iget v2, v0, Landroid/graphics/Rect;->left:I
    add-int/2addr v1, v2
    invoke-virtual {v0}, Landroid/graphics/Rect;->height()I
    move-result v2
    div-int/lit8 v3, v2, 0xa
    iget v4, v0, Landroid/graphics/Rect;->top:I
    add-int/2addr v4, v3
    iget v5, v0, Landroid/graphics/Rect;->bottom:I
    sub-int/2addr v5, v3
    if-gt v5, v4, :ok
    const/4 v6, 0x0
    return v6
    :ok
    sget-object v6, LControlMonkey;->sRandom:Ljava/util/Random;
    invoke-virtual {v6}, Ljava/util/Random;->nextBoolean()Z
    move-result v7
    if-eqz v7, :noswap
    move v8, v4
    move v4, v5
    move v5, v8
    :noswap
    move v8, v1
    move v9, v4
    move v10, v1
    move v11, v5
    const/4 v12, 0x6
    const/16 v13, 0xc8
    invoke-static/range {v8 .. v13}, LControlMonkey;->swipe(IIIIII)Z
    move-result v14
    return v14
.end method

.method private static globalGesture()Z
    .registers 14
    sget v2, LControlMonkey;->sGestureSeq:I
    add-int/lit8 v0, v2, 0x1
    sput v0, LControlMonkey;->sGestureSeq:I
    and-int/lit8 v2, v2, 0x3
    sget-object v0, LControlMonkey;->sRandom:Ljava/util/Random;
    const/16 v3, 0x96
    invoke-virtual {v0, v3}, Ljava/util/Random;->nextInt(I)I
    move-result v4
    add-int/lit8 v4, v4, 0x32
    const/16 v5, 0xc3
    invoke-virtual {v0, v5}, Ljava/util/Random;->nextInt(I)I
    move-result v6
    add-int/lit8 v6, v6, 0x32
    const/16 v8, 0x14
    move v9, v4
    const/16 v10, 0x113
    move v11, v4
    const/4 v7, 0x0
    if-eq v2, v7, :go
    const/16 v8, 0x113
    move v9, v4
    const/16 v10, 0x14
    move v11, v4
    const/4 v7, 0x1
    if-eq v2, v7, :go
    move v8, v6
    const/16 v9, 0xc8
    move v10, v6
    const/16 v11, 0x1e
    const/4 v7, 0x2
    if-eq v2, v7, :go
    move v8, v6
    const/16 v9, 0x1e
    move v10, v6
    const/16 v11, 0xc8
    :go
    const/16 v12, 0x8
    const/16 v13, 0x12c
    invoke-static/range {v8 .. v13}, LControlMonkey;->swipe(IIIIII)Z
    move-result v7
    return v7
.end method

.method private static randTap()Z
    .registers 6
    sget-object v0, LControlMonkey;->sRandom:Ljava/util/Random;
    const/16 v1, 0x128
    invoke-virtual {v0, v1}, Ljava/util/Random;->nextInt(I)I
    move-result v2
    const/16 v3, 0xf0
    invoke-virtual {v0, v3}, Ljava/util/Random;->nextInt(I)I
    move-result v4
    invoke-static {v2, v4}, LControlMonkey;->tap(II)Z
    move-result v5
    return v5
.end method

# ---------------------------------------------------------------- uiautomation

.method private static connect()V
    .registers 8
    invoke-static {}, Landroid/os/Looper;->prepareMainLooper()V
    new-instance v0, Landroid/os/HandlerThread;
    const-string v1, "ControlMonkey"
    invoke-direct {v0, v1}, Landroid/os/HandlerThread;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0}, Landroid/os/HandlerThread;->start()V
    invoke-virtual {v0}, Landroid/os/HandlerThread;->getLooper()Landroid/os/Looper;
    move-result-object v1
    new-instance v2, Landroid/app/UiAutomationConnection;
    invoke-direct {v2}, Landroid/app/UiAutomationConnection;-><init>()V
    new-instance v3, Landroid/app/UiAutomation;
    invoke-direct {v3, v1, v2}, Landroid/app/UiAutomation;-><init>(Landroid/os/Looper;Landroid/app/IUiAutomationConnection;)V
    invoke-virtual {v3}, Landroid/app/UiAutomation;->connect()V
    const-wide/16 v4, 0x1f4
    invoke-static {v4, v5}, Landroid/os/SystemClock;->sleep(J)V
    invoke-virtual {v3}, Landroid/app/UiAutomation;->getServiceInfo()Landroid/accessibilityservice/AccessibilityServiceInfo;
    move-result-object v4
    iget v5, v4, Landroid/accessibilityservice/AccessibilityServiceInfo;->flags:I
    or-int/lit8 v5, v5, 0x42
    iput v5, v4, Landroid/accessibilityservice/AccessibilityServiceInfo;->flags:I
    invoke-virtual {v3, v4}, Landroid/app/UiAutomation;->setServiceInfo(Landroid/accessibilityservice/AccessibilityServiceInfo;)V
    const-wide/16 v4, 0x1f4
    invoke-static {v4, v5}, Landroid/os/SystemClock;->sleep(J)V
    sput-object v3, LControlMonkey;->sUi:Landroid/app/UiAutomation;
    return-void
.end method

.method private static getRoot2()Landroid/view/accessibility/AccessibilityNodeInfo;
    .registers 14
    sget-object v0, LControlMonkey;->sUi:Landroid/app/UiAutomation;
    invoke-virtual {v0}, Landroid/app/UiAutomation;->getWindowsOnAllDisplays()Landroid/util/SparseArray;
    move-result-object v0
    const/4 v1, 0x2
    invoke-virtual {v0, v1}, Landroid/util/SparseArray;->get(I)Ljava/lang/Object;
    move-result-object v1
    check-cast v1, Ljava/util/List;
    const/4 v2, 0x0
    const/4 v3, 0x0
    const/4 v4, 0x0
    const/4 v5, 0x0
    const/4 v6, 0x0
    if-eqz v1, :store_wc
    invoke-interface {v1}, Ljava/util/List;->size()I
    move-result v2
    const/4 v8, 0x0
    :wloop
    if-ge v8, v2, :store_wc
    invoke-interface {v1, v8}, Ljava/util/List;->get(I)Ljava/lang/Object;
    move-result-object v9
    check-cast v9, Landroid/view/accessibility/AccessibilityWindowInfo;
    invoke-virtual {v9}, Landroid/view/accessibility/AccessibilityWindowInfo;->getRoot()Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v10
    if-eqz v10, :wnext
    invoke-virtual {v10}, Landroid/view/accessibility/AccessibilityNodeInfo;->getPackageName()Ljava/lang/CharSequence;
    move-result-object v11
    invoke-static {v11}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v11
    if-nez v3, :not_w0
    move-object v3, v10
    invoke-virtual {v9}, Landroid/view/accessibility/AccessibilityWindowInfo;->isFocused()Z
    move-result v4
    :not_w0
    invoke-virtual {v9}, Landroid/view/accessibility/AccessibilityWindowInfo;->isFocused()Z
    move-result v12
    invoke-static {v11, v12}, LControlMonkey;->isOverlayPkg(Ljava/lang/String;Z)Z
    move-result v12
    if-eqz v12, :wnext
    move-object v5, v10
    invoke-virtual {v9}, Landroid/view/accessibility/AccessibilityWindowInfo;->isFocused()Z
    move-result v6
    goto :store_wc
    :wnext
    add-int/lit8 v8, v8, 0x1
    goto :wloop
    :store_wc
    sput v2, LControlMonkey;->sWinCount:I
    if-eqz v5, :use_w0
    move-object v10, v5
    move v13, v6
    goto :set_state
    :use_w0
    move-object v10, v3
    move v13, v4
    :set_state
    sput-boolean v13, LControlMonkey;->sFocused:Z
    if-eqz v10, :no_root
    invoke-virtual {v10}, Landroid/view/accessibility/AccessibilityNodeInfo;->getPackageName()Ljava/lang/CharSequence;
    move-result-object v11
    invoke-static {v11}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v11
    sput-object v11, LControlMonkey;->sRootPkg:Ljava/lang/String;
    return-object v10
    :no_root
    const-string v11, ""
    sput-object v11, LControlMonkey;->sRootPkg:Ljava/lang/String;
    const/4 v10, 0x0
    return-object v10
.end method

# ---------------------------------------------------------------- self-heal wake

.method private static isDisplay2On()Z
    .registers 4
    invoke-static {}, Landroid/hardware/display/DisplayManagerGlobal;->getInstance()Landroid/hardware/display/DisplayManagerGlobal;
    move-result-object v0
    const/4 v1, 0x2
    invoke-virtual {v0, v1}, Landroid/hardware/display/DisplayManagerGlobal;->getRealDisplay(I)Landroid/view/Display;
    move-result-object v0
    if-nez v0, :cond_e
    const/4 v1, 0x0
    return v1
    :cond_e
    invoke-virtual {v0}, Landroid/view/Display;->getState()I
    move-result v1
    const/4 v2, 0x2
    if-eq v1, v2, :on
    const/4 v3, 0x0
    return v3
    :on
    const/4 v3, 0x1
    return v3
.end method

.method private static tryWake()V
    .registers 8
    sget-object v1, LControlMonkey;->sWakeCtx:Landroid/content/Context;
    if-nez v1, :have_ctx
    invoke-static {}, Landroid/app/ActivityThread;->systemMain()Landroid/app/ActivityThread;
    move-result-object v0
    invoke-virtual {v0}, Landroid/app/ActivityThread;->getSystemContext()Landroid/app/ContextImpl;
    move-result-object v1
    check-cast v1, Landroid/content/Context;
    sput-object v1, LControlMonkey;->sWakeCtx:Landroid/content/Context;
    :have_ctx
    new-instance v2, Landroid/view/KeyEvent;
    const/4 v3, 0x0
    const/16 v4, 0x31
    invoke-direct {v2, v3, v4}, Landroid/view/KeyEvent;-><init>(II)V
    new-instance v3, Landroid/content/Intent;
    const-string v4, "com.android.externaldisplay.action.REAR_GESTURE_KEY"
    invoke-direct {v3, v4}, Landroid/content/Intent;-><init>(Ljava/lang/String;)V
    const-string v4, "android.intent.extra.KEY_EVENT"
    invoke-virtual {v3, v4, v2}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Landroid/os/Parcelable;)Landroid/content/Intent;
    const v4, 0x11000000
    invoke-virtual {v3, v4}, Landroid/content/Intent;->addFlags(I)Landroid/content/Intent;
    new-instance v4, Landroid/content/ComponentName;
    const-string v5, "com.android.externaldisplay"
    const-string v6, "com.android.externaldisplay.secondary.RearGestureKeyReceiver"
    invoke-direct {v4, v5, v6}, Landroid/content/ComponentName;-><init>(Ljava/lang/String;Ljava/lang/String;)V
    invoke-virtual {v3, v4}, Landroid/content/Intent;->setComponent(Landroid/content/ComponentName;)Landroid/content/Intent;
    invoke-virtual {v1, v3}, Landroid/content/Context;->sendBroadcast(Landroid/content/Intent;)V
    return-void
.end method

# ---------------------------------------------------------------- v2 coverage / actions

.method private static setRes(Ljava/lang/String;Ljava/lang/String;I)V
    .registers 3
    sput-object p0, LControlMonkey;->sLastLabel:Ljava/lang/String;
    sput-object p1, LControlMonkey;->sLastTarget:Ljava/lang/String;
    sput p2, LControlMonkey;->sLastOk:I
    return-void
.end method

.method private static addTried(Ljava/lang/String;)V
    .registers 6
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    sget v1, LControlMonkey;->sCurPageId:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, "::"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, p0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    sget-object v1, LControlMonkey;->sTried:Ljava/util/HashMap;
    invoke-virtual {v1, v0}, Ljava/util/HashMap;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v2
    if-nez v2, :existing
    const/4 v3, 0x1
    invoke-static {v3}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v2
    invoke-virtual {v1, v0, v2}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
    :existing
    check-cast v2, Ljava/lang/Integer;
    invoke-virtual {v2}, Ljava/lang/Integer;->intValue()I
    move-result v3
    add-int/lit8 v3, v3, 0x1
    invoke-static {v3}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v2
    invoke-virtual {v1, v0, v2}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    return-void
.end method

.method private static markElemTried(LNodeInfo;)V
    .registers 4
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "E:"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v1, p0, LNodeInfo;->sig:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    invoke-static {v0}, LControlMonkey;->addTried(Ljava/lang/String;)V
    return-void
.end method

.method private static triedElem(LNodeInfo;)I
    .registers 6
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    sget v1, LControlMonkey;->sCurPageId:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, "::E:"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v1, p0, LNodeInfo;->sig:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    sget-object v1, LControlMonkey;->sTried:Ljava/util/HashMap;
    invoke-virtual {v1, v0}, Ljava/util/HashMap;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v2
    if-eqz v2, :zero
    check-cast v2, Ljava/lang/Integer;
    invoke-virtual {v2}, Ljava/lang/Integer;->intValue()I
    move-result v3
    return v3
    :zero
    const/4 v3, 0x0
    return v3
.end method

.method private static nodeTarget(LNodeInfo;)Ljava/lang/String;
    .registers 8
    const/4 v0, 0x0
    iget-object v1, p0, LNodeInfo;->rid:Ljava/lang/String;
    if-eqz v1, :nt_chk_desc
    invoke-virtual {v1}, Ljava/lang/String;->length()I
    move-result v2
    if-lez v2, :nt_chk_desc
    const-string v2, "R:"
    invoke-virtual {v2, v1}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    goto :nt_have_key
    :nt_chk_desc
    iget-object v1, p0, LNodeInfo;->desc:Ljava/lang/String;
    if-eqz v1, :nt_chk_cls
    invoke-virtual {v1}, Ljava/lang/String;->length()I
    move-result v2
    if-lez v2, :nt_chk_cls
    const-string v2, "D:"
    invoke-virtual {v2, v1}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    goto :nt_have_key
    :nt_chk_cls
    iget-object v1, p0, LNodeInfo;->cls:Ljava/lang/String;
    if-eqz v1, :nt_have_key
    invoke-virtual {v1}, Ljava/lang/String;->length()I
    move-result v2
    if-lez v2, :nt_have_key
    const-string v2, "C:"
    invoke-virtual {v2, v1}, Ljava/lang/String;->concat(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    :nt_have_key
    invoke-static {v0}, LControlMonkey;->sanitizeKey(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    sput-object v0, LControlMonkey;->sLastTargetKey:Ljava/lang/String;
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    iget-object v1, p0, LNodeInfo;->cls:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, "|"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v1, p0, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, "|"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v1, p0, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, "|"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v1, p0, LNodeInfo;->bounds:Landroid/graphics/Rect;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    return-object v0
.end method

.method private static beginPage(Ljava/util/ArrayList;)I
    .registers 14
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v1
    move v11, v1
    const/4 v1, 0x0
    :kloop
    if-ge v1, v11, :kdone
    invoke-virtual {p0, v1}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v2
    check-cast v2, LNodeInfo;
    iget-object v3, v2, LNodeInfo;->sig:Ljava/lang/String;
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v3, ";"
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    add-int/lit8 v1, v1, 0x1
    goto :kloop
    :kdone
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    sget-object v1, LControlMonkey;->sLastPage:Ljava/lang/String;
    const/4 v2, 0x0
    if-eqz v1, :have_last
    invoke-virtual {v0, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v2
    :have_last
    if-nez v2, :same
    const/4 v2, 0x0
    sput v2, LControlMonkey;->sSamePageStreak:I
    sput-object v0, LControlMonkey;->sLastPage:Ljava/lang/String;
    goto :streak_done
    :same
    sget v2, LControlMonkey;->sSamePageStreak:I
    add-int/lit8 v2, v2, 0x1
    sput v2, LControlMonkey;->sSamePageStreak:I
    :streak_done
    sget-object v1, LControlMonkey;->sPages:Ljava/util/HashMap;
    invoke-virtual {v1, v0}, Ljava/util/HashMap;->get(Ljava/lang/Object;)Ljava/lang/Object;
    move-result-object v2
    if-nez v2, :existing
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v3
    add-int/lit8 v3, v3, 0x1
    invoke-static {v3}, Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;
    move-result-object v4
    invoke-virtual {v1, v0, v4}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    const-string v4, ""
    const/4 v5, 0x0
    :floop
    if-ge v5, v11, :floop_done
    invoke-virtual {p0, v5}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v6
    check-cast v6, LNodeInfo;
    invoke-static {v6}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v7
    if-eqz v7, :fnext
    new-instance v4, Ljava/lang/StringBuilder;
    invoke-direct {v4}, Ljava/lang/StringBuilder;-><init>()V
    iget-object v7, v6, LNodeInfo;->cls:Ljava/lang/String;
    invoke-virtual {v4, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v7, "|"
    invoke-virtual {v4, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v7, v6, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v4, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v7, "|"
    invoke-virtual {v4, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v7, v6, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v4, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v7, "|nodes="
    invoke-virtual {v4, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4, v11}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v4}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v4
    goto :floop_done
    :fnext
    add-int/lit8 v5, v5, 0x1
    goto :floop
    :floop_done
    sget-object v6, LControlMonkey;->sPageLabels:Ljava/util/ArrayList;
    invoke-virtual {v6, v4}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z
    sput v3, LControlMonkey;->sCurPageId:I
    return v3
    :existing
    check-cast v2, Ljava/lang/Integer;
    invoke-virtual {v2}, Ljava/lang/Integer;->intValue()I
    move-result v3
    sput v3, LControlMonkey;->sCurPageId:I
    return v3
.end method

.method private static injectKeyEvent(Landroid/view/KeyEvent;)Z
    .registers 5
    invoke-static {}, Landroid/hardware/input/InputManagerGlobal;->getInstance()Landroid/hardware/input/InputManagerGlobal;
    move-result-object v0
    const/4 v1, 0x1
    invoke-virtual {v0, p0, v1}, Landroid/hardware/input/InputManagerGlobal;->injectInputEvent(Landroid/view/InputEvent;I)Z
    move-result v2
    return v2
.end method

.method private static backKey()Z
    .registers 16
    const/4 v15, 0x2
    :retry
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v1
    move-wide v3, v1
    new-instance v0, Landroid/view/KeyEvent;
    const/4 v5, 0x0
    const/4 v6, 0x4
    const/4 v7, 0x0
    const/4 v8, 0x0
    const/4 v9, -0x1
    const/4 v10, 0x0
    const/4 v11, 0x0
    const/16 v12, 0x101
    invoke-direct/range {v0 .. v12}, Landroid/view/KeyEvent;-><init>(JJIIIIIIII)V
    const/4 v1, 0x2
    invoke-virtual {v0, v1}, Landroid/view/KeyEvent;->setDisplayId(I)V
    invoke-static {v0}, LControlMonkey;->injectKeyEvent(Landroid/view/KeyEvent;)Z
    move-result v13
    const-wide/16 v1, 0x1e
    invoke-static {v1, v2}, Landroid/os/SystemClock;->sleep(J)V
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v1
    move-wide v3, v1
    new-instance v0, Landroid/view/KeyEvent;
    const/4 v5, 0x1
    const/4 v6, 0x4
    const/4 v7, 0x0
    const/4 v8, 0x0
    const/4 v9, -0x1
    const/4 v10, 0x0
    const/4 v11, 0x0
    const/16 v12, 0x101
    invoke-direct/range {v0 .. v12}, Landroid/view/KeyEvent;-><init>(JJIIIIIIII)V
    const/4 v1, 0x2
    invoke-virtual {v0, v1}, Landroid/view/KeyEvent;->setDisplayId(I)V
    invoke-static {v0}, LControlMonkey;->injectKeyEvent(Landroid/view/KeyEvent;)Z
    move-result v14
    and-int v13, v13, v14
    if-nez v13, :success
    add-int/lit8 v15, v15, -0x1
    if-gtz v15, :do_retry
    const/4 v13, 0x0
    return v13
    :do_retry
    const-wide/16 v1, 0x96
    invoke-static {v1, v2}, Landroid/os/SystemClock;->sleep(J)V
    goto :retry
    :success
    const/4 v13, 0x1
    return v13
.end method

.method private static longPress(II)Z
    .registers 14
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v0
    move-wide v2, v0
    const/4 v4, 0x0
    int-to-float v5, p0
    int-to-float v6, p1
    invoke-static/range {v0 .. v6}, LControlMonkey;->makeEvent(JJIFF)Landroid/view/MotionEvent;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->injectEvent(Landroid/view/MotionEvent;)Z
    move-result v8
    const-wide/16 v9, 0x2d0
    invoke-static {v9, v10}, Landroid/os/SystemClock;->sleep(J)V
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v2
    const/4 v4, 0x1
    int-to-float v5, p0
    int-to-float v6, p1
    invoke-static/range {v0 .. v6}, LControlMonkey;->makeEvent(JJIFF)Landroid/view/MotionEvent;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->injectEvent(Landroid/view/MotionEvent;)Z
    move-result v7
    or-int v11, v8, v7
    return v11
.end method

.method private static longPressNode(LNodeInfo;)Z
    .registers 6
    iget-object v0, p0, LNodeInfo;->bounds:Landroid/graphics/Rect;
    invoke-virtual {v0}, Landroid/graphics/Rect;->centerX()I
    move-result v1
    invoke-virtual {v0}, Landroid/graphics/Rect;->centerY()I
    move-result v2
    invoke-static {v1, v2}, LControlMonkey;->longPress(II)Z
    move-result v3
    return v3
.end method

.method private static chooseAndAct(Ljava/util/ArrayList;)V
    .registers 16
    sget-object v0, LControlMonkey;->sRandom:Ljava/util/Random;
    const/16 v1, 0x64
    invoke-virtual {v0, v1}, Ljava/util/Random;->nextInt(I)I
    move-result v2
    sget v3, LControlMonkey;->sSamePageStreak:I
    const/16 v4, 0x6
    if-ge v3, v4, :escape
    goto :normal

    :normal
    sget v3, LControlMonkey;->sGesturePct:I
    if-ge v2, v3, :not_gesture
    goto :do_gesture
    :not_gesture
    sget-boolean v3, LControlMonkey;->sFocused:Z
    if-eqz v3, :no_back
    sget v3, LControlMonkey;->sGesturePct:I
    add-int/lit8 v3, v3, 0xa
    if-lt v2, v3, :do_back
    :no_back
    invoke-static {p0}, LControlMonkey;->pickCandidate(Ljava/util/ArrayList;)LNodeInfo;
    move-result-object v5
    if-nez v5, :have_node
    invoke-static {}, LControlMonkey;->randTap()Z
    move-result v6
    const-string v0, "TAP_RANDOM"
    const-string v1, "-"
    invoke-static {v0, v1, v6}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    return-void
    :have_node
    invoke-static {v5}, LControlMonkey;->markElemTried(LNodeInfo;)V
    invoke-static {v5}, LControlMonkey;->markVisited(LNodeInfo;)V
    sget-object v0, LControlMonkey;->sRandom:Ljava/util/Random;
    const/16 v1, 0x64
    invoke-virtual {v0, v1}, Ljava/util/Random;->nextInt(I)I
    move-result v2
    iget-boolean v3, v5, LNodeInfo;->scrollable:Z
    if-eqz v3, :chk_long
    const/16 v4, 0x32
    if-lt v2, v4, :do_swipe_node
    :chk_long
    const/16 v4, 0x14
    if-lt v2, v4, :do_long_node
    invoke-static {v5}, LControlMonkey;->tapNode(LNodeInfo;)Z
    move-result v6
    const-string v0, "TAP_NODE"
    goto :node_res
    :do_swipe_node
    invoke-static {v5}, LControlMonkey;->swipeInNode(LNodeInfo;)Z
    move-result v6
    const-string v0, "SWIPE_NODE"
    goto :node_res
    :do_long_node
    invoke-static {v5}, LControlMonkey;->longPressNode(LNodeInfo;)Z
    move-result v6
    const-string v0, "LONG_NODE"
    :node_res
    invoke-static {v5}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v7
    invoke-static {v0, v7, v6}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    return-void

    :escape
    sget-boolean v3, LControlMonkey;->sFocused:Z
    if-eqz v3, :esc_not_focused
    const/16 v4, 0x23
    if-lt v2, v4, :do_back_esc
    const/16 v4, 0x50
    if-lt v2, v4, :do_long_esc
    goto :do_gesture
    :esc_not_focused
    const/16 v4, 0x23
    if-lt v2, v4, :do_long_esc
    goto :do_gesture
    :do_back_esc
    sget v6, LControlMonkey;->sEscapes:I
    add-int/lit8 v6, v6, 0x1
    sput v6, LControlMonkey;->sEscapes:I
    invoke-static {}, LControlMonkey;->backKey()Z
    move-result v5
    const-string v6, "BACK"
    invoke-static {v6}, LControlMonkey;->addTried(Ljava/lang/String;)V
    const-string v0, "ESCAPE_BACK"
    const-string v1, "back"
    invoke-static {v0, v1, v5}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    return-void
    :do_long_esc
    invoke-static {p0}, LControlMonkey;->pickCandidate(Ljava/util/ArrayList;)LNodeInfo;
    move-result-object v5
    if-nez v5, :esc_long_ok
    goto :do_gesture
    :esc_long_ok
    sget v6, LControlMonkey;->sEscapes:I
    add-int/lit8 v6, v6, 0x1
    sput v6, LControlMonkey;->sEscapes:I
    invoke-static {v5}, LControlMonkey;->markElemTried(LNodeInfo;)V
    invoke-static {v5}, LControlMonkey;->markVisited(LNodeInfo;)V
    invoke-static {v5}, LControlMonkey;->longPressNode(LNodeInfo;)Z
    move-result v6
    invoke-static {v5}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v7
    const-string v0, "ESCAPE_LONG"
    invoke-static {v0, v7, v6}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    return-void
    :do_back
    invoke-static {}, LControlMonkey;->backKey()Z
    move-result v5
    const-string v6, "BACK"
    invoke-static {v6}, LControlMonkey;->addTried(Ljava/lang/String;)V
    const-string v0, "BACK"
    const-string v1, "back"
    invoke-static {v0, v1, v5}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    return-void
    :do_gesture
    invoke-static {}, LControlMonkey;->globalGesture()Z
    move-result v5
    const-string v6, "G"
    invoke-static {v6}, LControlMonkey;->addTried(Ljava/lang/String;)V
    const-string v0, "GESTURE"
    const-string v1, "-"
    invoke-static {v0, v1, v5}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    return-void
.end method

# ---------------------------------------------------------------- fastbot decider (optional)

.method private static esc(Ljava/lang/String;)Ljava/lang/String;
    .registers 4
    if-nez p0, :not_null
    const-string v0, ""
    return-object v0
    :not_null
    const-string v0, "&"
    const-string v1, "&amp;"
    invoke-virtual {p0, v0, v1}, Ljava/lang/String;->replace(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object p0
    const-string v0, "<"
    const-string v1, "&lt;"
    invoke-virtual {p0, v0, v1}, Ljava/lang/String;->replace(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object p0
    const-string v0, ">"
    const-string v1, "&gt;"
    invoke-virtual {p0, v0, v1}, Ljava/lang/String;->replace(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object p0
    const-string v0, "\""
    const-string v1, "&quot;"
    invoke-virtual {p0, v0, v1}, Ljava/lang/String;->replace(Ljava/lang/CharSequence;Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object p0
    return-object p0
.end method

.method private static nodeXml(Landroid/view/accessibility/AccessibilityNodeInfo;ILjava/lang/StringBuilder;I)V
    .registers 26
    move-object/from16 v0, p0
    move/from16 v1, p1
    move-object/from16 v2, p2
    move/from16 v3, p3
    if-eqz v0, :ret
    const/16 v4, 0x19
    if-gt v3, v4, :ret
    const-string v4, "<node index=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v4, "\" text=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getText()Ljava/lang/CharSequence;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->esc(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "\" resource-id=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getViewIdResourceName()Ljava/lang/String;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->esc(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "\" class=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getClassName()Ljava/lang/CharSequence;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->esc(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "\" package=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getPackageName()Ljava/lang/CharSequence;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->esc(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "\" content-desc=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getContentDescription()Ljava/lang/CharSequence;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->esc(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "\" checkable=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isCheckable()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" checked=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isChecked()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" clickable=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isClickable()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" enabled=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isEnabled()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" focusable=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isFocusable()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" focused=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isFocused()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" scrollable=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isScrollable()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" long-clickable=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isLongClickable()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" password=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isPassword()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" selected=\""
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->isSelected()Z
    move-result v5
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Z)Ljava/lang/StringBuilder;
    const-string v4, "\" bounds=\"["
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    new-instance v5, Landroid/graphics/Rect;
    invoke-direct {v5}, Landroid/graphics/Rect;-><init>()V
    invoke-virtual {v0, v5}, Landroid/view/accessibility/AccessibilityNodeInfo;->getBoundsInScreen(Landroid/graphics/Rect;)V
    iget v6, v5, Landroid/graphics/Rect;->left:I
    invoke-virtual {v2, v6}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v4, ","
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget v6, v5, Landroid/graphics/Rect;->top:I
    invoke-virtual {v2, v6}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v4, "]["
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget v6, v5, Landroid/graphics/Rect;->right:I
    invoke-virtual {v2, v6}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v4, ","
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget v6, v5, Landroid/graphics/Rect;->bottom:I
    invoke-virtual {v2, v6}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v4, "]\">"
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Landroid/view/accessibility/AccessibilityNodeInfo;->getChildCount()I
    move-result v6
    const/4 v7, 0x0
    :cloop
    if-ge v7, v6, :cdone
    invoke-virtual {v0, v7}, Landroid/view/accessibility/AccessibilityNodeInfo;->getChild(I)Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v8
    add-int/lit8 v9, v3, 0x1
    invoke-static {v8, v7, v2, v9}, LControlMonkey;->nodeXml(Landroid/view/accessibility/AccessibilityNodeInfo;ILjava/lang/StringBuilder;I)V
    add-int/lit8 v7, v7, 0x1
    goto :cloop
    :cdone
    const-string v4, "</node>"
    invoke-virtual {v2, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    :ret
    return-void
.end method

.method private static buildPageXml(Landroid/view/accessibility/AccessibilityNodeInfo;)Ljava/lang/String;
    .registers 4
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const/4 v1, 0x0
    const/4 v2, 0x0
    invoke-static {p0, v1, v0, v2}, LControlMonkey;->nodeXml(Landroid/view/accessibility/AccessibilityNodeInfo;ILjava/lang/StringBuilder;I)V
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    return-object v1
.end method

.method private static fbInit()V
    .registers 6
    const-string v0, "[ControlMonkey] fastbot decider: InitAgent(Reuse, externaldisplay_d2)"
    invoke-static {v0}, LControlMonkey;->p(Ljava/lang/String;)V
    :fbi_try_start
    sget-object v0, Lcom/bytedance/fastbot/AiClient$AlgorithmType;->Reuse:Lcom/bytedance/fastbot/AiClient$AlgorithmType;
    const-string v1, "externaldisplay_d2"
    invoke-static {v0, v1}, Lcom/bytedance/fastbot/AiClient;->InitAgent(Lcom/bytedance/fastbot/AiClient$AlgorithmType;Ljava/lang/String;)V
    goto :fbi_ret
    :fbi_try_end
    .catch Ljava/lang/Exception; {:fbi_try_start .. :fbi_try_end} :fbi_catch
    :fbi_ret
    return-void
    :fbi_catch
    move-exception v5
    const/4 v1, 0x0
    sput-boolean v1, LControlMonkey;->sUseFastbot:Z
    new-instance v2, Ljava/lang/StringBuilder;
    invoke-direct {v2}, Ljava/lang/StringBuilder;-><init>()V
    const-string v3, "[ControlMonkey] fastbot InitAgent failed, fallback heuristic: "
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    invoke-static {v2}, LControlMonkey;->p(Ljava/lang/String;)V
    return-void
.end method

.method private static pageActId()Ljava/lang/String;
    .registers 4
    sget-object v0, LControlMonkey;->sLastPage:Ljava/lang/String;
    if-nez v0, :has
    const-string v0, "d2_0"
    return-object v0
    :has
    invoke-virtual {v0}, Ljava/lang/String;->hashCode()I
    move-result v1
    invoke-static {v1}, Ljava/lang/Integer;->toHexString(I)Ljava/lang/String;
    move-result-object v1
    new-instance v2, Ljava/lang/StringBuilder;
    invoke-direct {v2}, Ljava/lang/StringBuilder;-><init>()V
    const-string v3, "d2_"
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    return-object v1
.end method

.method private static listInt(Ljava/util/List;I)I
    .registers 4
    invoke-interface {p0, p1}, Ljava/util/List;->get(I)Ljava/lang/Object;
    move-result-object v0
    check-cast v0, Ljava/lang/Number;
    invoke-virtual {v0}, Ljava/lang/Number;->intValue()I
    move-result v1
    return v1
.end method

.method private static findNodeAt(Ljava/util/ArrayList;II)LNodeInfo;
    .registers 12
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    const/4 v2, 0x0
    const/4 v3, 0x0
    :floop
    if-ge v1, v0, :fend
    invoke-virtual {p0, v1}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v4
    check-cast v4, LNodeInfo;
    invoke-static {v4}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v5
    if-eqz v5, :fnext
    iget-object v5, v4, LNodeInfo;->bounds:Landroid/graphics/Rect;
    invoke-virtual {v5, p1, p2}, Landroid/graphics/Rect;->contains(II)Z
    move-result v6
    if-eqz v6, :fnext
    invoke-virtual {v5}, Landroid/graphics/Rect;->width()I
    move-result v6
    invoke-virtual {v5}, Landroid/graphics/Rect;->height()I
    move-result v7
    mul-int/2addr v6, v7
    if-nez v2, :has_best
    move-object v2, v4
    move v3, v6
    goto :fnext
    :has_best
    if-gt v6, v3, :fnext
    move-object v2, v4
    move v3, v6
    :fnext
    add-int/lit8 v1, v1, 0x1
    goto :floop
    :fend
    return-object v2
.end method

.method private static markPointTried(Ljava/util/ArrayList;II)Ljava/lang/String;
    .registers 6
    invoke-static {p0, p1, p2}, LControlMonkey;->findNodeAt(Ljava/util/ArrayList;II)LNodeInfo;
    move-result-object v0
    if-eqz v0, :none
    invoke-static {v0}, LControlMonkey;->markVisited(LNodeInfo;)V
    invoke-static {v0}, LControlMonkey;->markElemTried(LNodeInfo;)V
    invoke-static {v0}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v1
    return-object v1
    :none
    const-string v1, "fb:rect"
    return-object v1
.end method

.method private static tapRect(IIII)Z
    .registers 14
    sub-int v4, p2, p0
    div-int/lit8 v4, v4, 0x8
    sub-int v5, p3, p1
    div-int/lit8 v5, v5, 0x8
    add-int v6, p0, v4
    sub-int v7, p2, v4
    if-gt v7, v6, :xok
    move v7, v6
    :xok
    sub-int v8, v7, v6
    if-lez v8, :xd
    sget-object v9, LControlMonkey;->sRandom:Ljava/util/Random;
    invoke-virtual {v9, v8}, Ljava/util/Random;->nextInt(I)I
    move-result v9
    add-int/2addr v6, v9
    :xd
    add-int v8, p1, v5
    sub-int v9, p3, v5
    if-gt v9, v8, :yok
    move v9, v8
    :yok
    sub-int v4, v9, v8
    if-lez v4, :yd
    sget-object v5, LControlMonkey;->sRandom:Ljava/util/Random;
    invoke-virtual {v5, v4}, Ljava/util/Random;->nextInt(I)I
    move-result v5
    add-int/2addr v8, v5
    :yd
    invoke-static {v6, v8}, LControlMonkey;->tap(II)Z
    move-result v4
    return v4
.end method

.method private static fbSwipeRect(IIIII)Z
    .registers 16
    if-gt p2, p0, :rok1
    const/4 p0, 0x0
    const/4 p1, 0x0
    const/16 p2, 0x128
    const/16 p3, 0xf0
    :rok1
    if-gt p3, p1, :rok2
    const/4 p0, 0x0
    const/4 p1, 0x0
    const/16 p2, 0x128
    const/16 p3, 0xf0
    :rok2
    sub-int v0, p2, p0
    div-int/lit8 v0, v0, 0x8
    sub-int v1, p3, p1
    div-int/lit8 v1, v1, 0x8
    add-int v2, p0, v0
    sub-int v3, p2, v0
    add-int v4, p1, v1
    sub-int v5, p3, v1
    if-gt v3, v2, :mok1
    move v2, p0
    move v3, p2
    :mok1
    if-gt v5, v4, :mok2
    move v4, p1
    move v5, p3
    :mok2
    add-int v6, v2, v3
    div-int/lit8 v6, v6, 0x2
    add-int v7, v4, v5
    div-int/lit8 v7, v7, 0x2
    move v8, v6
    move v9, v4
    move v0, v6
    move v1, v5
    const/4 v10, 0x0
    if-eq p4, v10, :go
    move v8, v6
    move v9, v5
    move v0, v6
    move v1, v4
    const/4 v10, 0x1
    if-eq p4, v10, :go
    move v8, v2
    move v9, v7
    move v0, v3
    move v1, v7
    const/4 v10, 0x2
    if-eq p4, v10, :go
    move v8, v3
    move v9, v7
    move v0, v2
    move v1, v7
    :go
    move v4, v8
    move v5, v9
    move v6, v0
    move v7, v1
    const/16 v8, 0x8
    const/16 v9, 0xfa
    invoke-static/range {v4 .. v9}, LControlMonkey;->swipe(IIIIII)Z
    move-result v10
    return v10
.end method

.method private static fbClickBlocked(LNodeInfo;)Z
    .registers 4
    if-eqz p0, :fb_null
    sget v1, LControlMonkey;->sThrVisit:I
    if-lez v1, :fb_chk_tried
    invoke-static {p0}, LControlMonkey;->visitCount(LNodeInfo;)I
    move-result v0
    if-ge v0, v1, :fb_blocked
    :fb_chk_tried
    sget v1, LControlMonkey;->sThrTried:I
    if-lez v1, :fb_not_blocked
    invoke-static {p0}, LControlMonkey;->triedElem(LNodeInfo;)I
    move-result v0
    if-ge v0, v1, :fb_blocked
    :fb_not_blocked
    const/4 v0, 0x0
    return v0
    :fb_blocked
    const/4 v0, 0x1
    return v0
    :fb_null
    const/4 v0, 0x0
    return v0
.end method

.method private static hasUntried(Ljava/util/ArrayList;)Z
    .registers 5
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    :hu_loop
    if-ge v1, v0, :hu_none
    invoke-virtual {p0, v1}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v2
    check-cast v2, LNodeInfo;
    invoke-static {v2}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v3
    if-eqz v3, :hu_next
    invoke-static {v2}, LControlMonkey;->triedElem(LNodeInfo;)I
    move-result v3
    if-nez v3, :hu_next
    const/4 v3, 0x1
    return v3
    :hu_next
    add-int/lit8 v1, v1, 0x1
    goto :hu_loop
    :hu_none
    const/4 v3, 0x0
    return v3
.end method

.method private static scrollGate(Ljava/util/ArrayList;)Z
    .registers 3
    invoke-static {p0}, LControlMonkey;->hasUntried(Ljava/util/ArrayList;)Z
    move-result v0
    if-eqz v0, :sg_no
    sget-object v0, LControlMonkey;->sRandom:Ljava/util/Random;
    const/16 v1, 0x64
    invoke-virtual {v0, v1}, Ljava/util/Random;->nextInt(I)I
    move-result v0
    sget v1, LControlMonkey;->sThrScrollPct:I
    if-ge v0, v1, :sg_no
    const/4 v0, 0x1
    return v0
    :sg_no
    const/4 v0, 0x0
    return v0
.end method

.method private static hardReset()V
    .registers 6
    :hr_try_start
    const/4 v0, 0x3
    new-array v0, v0, [Ljava/lang/String;
    const/4 v1, 0x0
    const-string v2, "sh"
    aput-object v2, v0, v1
    const/4 v1, 0x1
    const-string v2, "-c"
    aput-object v2, v0, v1
    const/4 v1, 0x2
    const-string v2, "(am force-stop com.myos.camera; input -d 2 motionevent CANCEL 150 120) >/dev/null 2>&1"
    aput-object v2, v0, v1
    invoke-static {}, Ljava/lang/Runtime;->getRuntime()Ljava/lang/Runtime;
    move-result-object v1
    invoke-virtual {v1, v0}, Ljava/lang/Runtime;->exec([Ljava/lang/String;)Ljava/lang/Process;
    move-result-object v0
    invoke-virtual {v0}, Ljava/lang/Process;->waitFor()I
    :hr_try_end
    .catch Ljava/lang/Exception; {:hr_try_start .. :hr_try_end} :hr_catch
    goto :hr_wake
    :hr_catch
    move-exception v0
    new-instance v1, Ljava/lang/StringBuilder;
    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V
    const-string v2, "[ControlMonkey] hardReset failed: "
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-static {v1}, LControlMonkey;->p(Ljava/lang/String;)V
    :hr_wake
    invoke-static {}, LControlMonkey;->isDisplay2On()Z
    move-result v0
    if-nez v0, :hr_sleep
    invoke-static {}, LControlMonkey;->tryWake()V
    :hr_sleep
    const-wide/16 v0, 0x320
    invoke-static {v0, v1}, Landroid/os/SystemClock;->sleep(J)V
    return-void
.end method

.method private static writeText(Ljava/lang/String;Ljava/lang/String;)V
    .registers 8
    if-eqz p0, :wt_done
    if-eqz p1, :wt_done
    :wt_try_start
    new-instance v0, Ljava/io/File;
    invoke-direct {v0, p0}, Ljava/io/File;-><init>(Ljava/lang/String;)V
    invoke-virtual {v0}, Ljava/io/File;->getParentFile()Ljava/io/File;
    move-result-object v0
    if-eqz v0, :wt_mk
    invoke-virtual {v0}, Ljava/io/File;->mkdirs()Z
    :wt_mk
    const-string v0, "UTF-8"
    invoke-virtual {p1, v0}, Ljava/lang/String;->getBytes(Ljava/lang/String;)[B
    move-result-object v1
    const/4 v2, 0x0
    new-array v3, v2, [Ljava/lang/String;
    invoke-static {p0, v3}, Ljava/nio/file/Paths;->get(Ljava/lang/String;[Ljava/lang/String;)Ljava/nio/file/Path;
    move-result-object v3
    new-array v2, v2, [Ljava/nio/file/OpenOption;
    invoke-static {v3, v1, v2}, Ljava/nio/file/Files;->write(Ljava/nio/file/Path;[B[Ljava/nio/file/OpenOption;)Ljava/nio/file/Path;
    :wt_try_end
    .catch Ljava/lang/Exception; {:wt_try_start .. :wt_try_end} :wt_catch
    goto :wt_done
    :wt_catch
    move-exception v4
    new-instance v1, Ljava/lang/StringBuilder;
    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V
    const-string v2, "[ControlMonkey] writeText failed: "
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1, p0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v2, " ("
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    const-string v2, ")"
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-static {v1}, LControlMonkey;->p(Ljava/lang/String;)V
    :wt_done
    return-void
.end method

.method private static savePageXml(ILjava/lang/String;)V
    .registers 5
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "/data/local/tmp/ControlMonkey/pages/page-"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, p0}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ".xml"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    invoke-static {v0, p1}, LControlMonkey;->writeText(Ljava/lang/String;Ljava/lang/String;)V
    return-void
.end method


.method private static isOverlayPkg(Ljava/lang/String;Z)Z
    .registers 5
    if-eqz p0, :no
    const-string v0, "permissioncontroller"
    invoke-virtual {p0, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v1
    if-nez v1, :yes
    const-string v0, "packageinstaller"
    invoke-virtual {p0, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v1
    if-nez v1, :yes
    if-eqz p1, :no
    const-string v0, "android"
    invoke-virtual {p0, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :yes
    const-string v0, "systemui"
    invoke-virtual {p0, v0}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v1
    if-nez v1, :yes
    :no
    const/4 v1, 0x0
    return v1
    :yes
    const/4 v1, 0x1
    return v1
.end method

.method private static hasExactText(Ljava/util/ArrayList;Ljava/lang/String;)Z
    .registers 8
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    :he_loop
    if-ge v1, v0, :he_no
    invoke-virtual {p0, v1}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v2
    check-cast v2, LNodeInfo;
    iget-object v3, v2, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v3, p1}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z
    move-result v4
    if-eqz v4, :he_desc
    const/4 v5, 0x1
    return v5
    :he_desc
    iget-object v3, v2, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v3, p1}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z
    move-result v4
    if-eqz v4, :he_next
    const/4 v5, 0x1
    return v5
    :he_next
    add-int/lit8 v1, v1, 0x1
    goto :he_loop
    :he_no
    const/4 v5, 0x0
    return v5
.end method

.method private static hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    .registers 8
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    :hc_loop
    if-ge v1, v0, :hc_no
    invoke-virtual {p0, v1}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v2
    check-cast v2, LNodeInfo;
    iget-object v3, v2, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v3, p1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v4
    if-eqz v4, :hc_desc
    const/4 v5, 0x1
    return v5
    :hc_desc
    iget-object v3, v2, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v3, p1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v4
    if-eqz v4, :hc_next
    const/4 v5, 0x1
    return v5
    :hc_next
    add-int/lit8 v1, v1, 0x1
    goto :hc_loop
    :hc_no
    const/4 v5, 0x0
    return v5
.end method

.method private static hasRidContaining(Ljava/util/ArrayList;Ljava/lang/String;)Z
    .registers 8
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    :hr_loop
    if-ge v1, v0, :hr_no
    invoke-virtual {p0, v1}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v2
    check-cast v2, LNodeInfo;
    iget-object v3, v2, LNodeInfo;->rid:Ljava/lang/String;
    invoke-virtual {v3, p1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v4
    if-eqz v4, :hr_next
    const/4 v5, 0x1
    return v5
    :hr_next
    add-int/lit8 v1, v1, 0x1
    goto :hr_loop
    :hr_no
    const/4 v5, 0x0
    return v5
.end method

.method private static findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    .registers 12
    array-length v0, p1
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v1
    const/4 v2, 0x0
    :fn_kw
    if-ge v2, v0, :fn_none
    aget-object v3, p1, v2
    const/4 v4, 0x0
    :fn_node
    if-ge v4, v1, :fn_kwnext
    invoke-virtual {p0, v4}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v5
    check-cast v5, LNodeInfo;
    iget-boolean v6, v5, LNodeInfo;->clickable:Z
    if-eqz v6, :fn_chkcls
    goto :fn_okcand
    :fn_chkcls
    iget-object v6, v5, LNodeInfo;->cls:Ljava/lang/String;
    const-string v7, "Button"
    invoke-virtual {v6, v7}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v6
    if-eqz v6, :fn_nnext
    :fn_okcand
    iget-object v6, v5, LNodeInfo;->text:Ljava/lang/String;
    invoke-virtual {v6, v3}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z
    move-result v7
    if-eqz v7, :fn_desc
    return-object v5
    :fn_desc
    iget-object v6, v5, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v6, v3}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z
    move-result v7
    if-eqz v7, :fn_nnext
    return-object v5
    :fn_nnext
    add-int/lit8 v4, v4, 0x1
    goto :fn_node
    :fn_kwnext
    add-int/lit8 v2, v2, 0x1
    goto :fn_kw
    :fn_none
    const/4 v5, 0x0
    return-object v5
.end method

.method private static initDlgKeywords()V
    .registers 4
    const/16 v0, 0xa
    new-array v0, v0, [Ljava/lang/String;
    const/4 v1, 0x0
    const-string v2, "While using the app"
    aput-object v2, v0, v1
    const/4 v1, 0x1
    const-string v2, "仅在使用该应用时允许"
    aput-object v2, v0, v1
    const/4 v1, 0x2
    const-string v2, "仅在使用时允许"
    aput-object v2, v0, v1
    const/4 v1, 0x3
    const-string v2, "使用时允许"
    aput-object v2, v0, v1
    const/4 v1, 0x4
    const-string v2, "Allow"
    aput-object v2, v0, v1
    const/4 v1, 0x5
    const-string v2, "允许"
    aput-object v2, v0, v1
    const/4 v1, 0x6
    const-string v2, "Only this time"
    aput-object v2, v0, v1
    const/4 v1, 0x7
    const-string v2, "仅此一次"
    aput-object v2, v0, v1
    const/16 v1, 0x8
    const-string v2, "OK"
    aput-object v2, v0, v1
    const/16 v1, 0x9
    const-string v2, "确定"
    aput-object v2, v0, v1
    sput-object v0, LControlMonkey;->sKwAllow:[Ljava/lang/String;
    const/4 v0, 0x2
    new-array v0, v0, [Ljava/lang/String;
    const/4 v1, 0x0
    const-string v2, "Wait"
    aput-object v2, v0, v1
    const/4 v1, 0x1
    const-string v2, "等待"
    aput-object v2, v0, v1
    sput-object v0, LControlMonkey;->sKwWait:[Ljava/lang/String;
    const/4 v0, 0x2
    new-array v0, v0, [Ljava/lang/String;
    const/4 v1, 0x0
    const-string v2, "Close app"
    aput-object v2, v0, v1
    const/4 v1, 0x1
    const-string v2, "关闭应用"
    aput-object v2, v0, v1
    sput-object v0, LControlMonkey;->sKwClose:[Ljava/lang/String;
    const/4 v0, 0x6
    new-array v0, v0, [Ljava/lang/String;
    const/4 v1, 0x0
    const-string v2, "Cancel"
    aput-object v2, v0, v1
    const/4 v1, 0x1
    const-string v2, "取消"
    aput-object v2, v0, v1
    const/4 v1, 0x2
    const-string v2, "Not now"
    aput-object v2, v0, v1
    const/4 v1, 0x3
    const-string v2, "稍后"
    aput-object v2, v0, v1
    const/4 v1, 0x4
    const-string v2, "No"
    aput-object v2, v0, v1
    const/4 v1, 0x5
    const-string v2, "否"
    aput-object v2, v0, v1
    sput-object v0, LControlMonkey;->sKwCancel:[Ljava/lang/String;
    const/4 v0, 0x4
    new-array v0, v0, [Ljava/lang/String;
    const/4 v1, 0x0
    const-string v2, "OK"
    aput-object v2, v0, v1
    const/4 v1, 0x1
    const-string v2, "确定"
    aput-object v2, v0, v1
    const/4 v1, 0x2
    const-string v2, "Yes"
    aput-object v2, v0, v1
    const/4 v1, 0x3
    const-string v2, "是"
    aput-object v2, v0, v1
    sput-object v0, LControlMonkey;->sKwOk:[Ljava/lang/String;
    return-void
.end method

.method private static detectDialog(Ljava/util/ArrayList;)I
    .registers 6
    sget-object v0, LControlMonkey;->sRootPkg:Ljava/lang/String;
    if-eqz v0, :chk_sys_pkg
    const-string v1, "permissioncontroller"
    invoke-virtual {v0, v1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v1
    if-nez v1, :ret_perm
    const-string v1, "packageinstaller"
    invoke-virtual {v0, v1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v1
    if-nez v1, :ret_perm
    :chk_sys_pkg
    sget-boolean v1, LControlMonkey;->sFocused:Z
    if-eqz v1, :chk_confirm
    if-eqz v0, :chk_confirm
    const-string v1, "android"
    invoke-virtual {v0, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :ret_sys
    const-string v1, "systemui"
    invoke-virtual {v0, v1}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v1
    if-nez v1, :ret_sys
    :chk_confirm
    const-string v2, "sub_screen_delete_confirm"
    invoke-static {p0, v2}, LControlMonkey;->hasRidContaining(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_confirm
    const-string v2, "sub_screen_delete_title"
    invoke-static {p0, v2}, LControlMonkey;->hasRidContaining(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_confirm
    const-string v2, "Delete"
    invoke-static {p0, v2}, LControlMonkey;->hasExactText(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-eqz v1, :chk_cn
    const-string v2, "Cancel"
    invoke-static {p0, v2}, LControlMonkey;->hasExactText(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_confirm
    :chk_cn
    const-string v2, "删除"
    invoke-static {p0, v2}, LControlMonkey;->hasExactText(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-eqz v1, :ret_none
    const-string v2, "取消"
    invoke-static {p0, v2}, LControlMonkey;->hasExactText(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_confirm
    :ret_none
    const/4 v1, 0x0
    return v1
    :ret_perm
    const/4 v1, 0x1
    return v1
    :ret_confirm
    const/4 v1, 0x2
    return v1
    :ret_sys
    const-string v2, "isn't responding"
    invoke-static {p0, v2}, LControlMonkey;->hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_block
    const-string v2, "keeps stopping"
    invoke-static {p0, v2}, LControlMonkey;->hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_block
    const-string v2, "has stopped"
    invoke-static {p0, v2}, LControlMonkey;->hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_block
    const-string v2, "无响应"
    invoke-static {p0, v2}, LControlMonkey;->hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_block
    const-string v2, "已停止运行"
    invoke-static {p0, v2}, LControlMonkey;->hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_block
    const-string v2, "Close app"
    invoke-static {p0, v2}, LControlMonkey;->hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_block
    const-string v2, "关闭应用"
    invoke-static {p0, v2}, LControlMonkey;->hasTextContains(Ljava/util/ArrayList;Ljava/lang/String;)Z
    move-result v1
    if-nez v1, :ret_block
    const/4 v1, 0x4
    return v1
    :ret_block
    const/4 v1, 0x3
    return v1
.end method

.method private static registerDialog()V
    .registers 4
    sget-object v0, LControlMonkey;->sLastPage:Ljava/lang/String;
    if-eqz v0, :no_key
    invoke-virtual {v0}, Ljava/lang/String;->hashCode()I
    move-result v0
    invoke-static {v0}, Ljava/lang/Integer;->toHexString(I)Ljava/lang/String;
    move-result-object v0
    goto :sig_ok
    :no_key
    const-string v0, "0"
    :sig_ok
    sget-object v1, LControlMonkey;->sDlgSig:Ljava/lang/String;
    if-eqz v1, :new_sig
    invoke-virtual {v1, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v2
    if-eqz v2, :new_sig
    sget v2, LControlMonkey;->sDlgCount:I
    add-int/lit8 v2, v2, 0x1
    sput v2, LControlMonkey;->sDlgCount:I
    goto :seen_chk
    :new_sig
    sput-object v0, LControlMonkey;->sDlgSig:Ljava/lang/String;
    const/4 v2, 0x1
    sput v2, LControlMonkey;->sDlgCount:I
    :seen_chk
    sget-object v1, LControlMonkey;->sDlgSeen:Ljava/util/HashSet;
    invoke-virtual {v1, v0}, Ljava/util/HashSet;->contains(Ljava/lang/Object;)Z
    move-result v2
    if-nez v2, :ret
    invoke-virtual {v1, v0}, Ljava/util/HashSet;->add(Ljava/lang/Object;)Z
    :ret
    return-void
.end method

.method private static dialogTypeName(I)Ljava/lang/String;
    .registers 3
    const/4 v0, 0x1
    if-eq p0, v0, :t_perm
    const/4 v0, 0x2
    if-eq p0, v0, :t_confirm
    const/4 v0, 0x3
    if-eq p0, v0, :t_sys
    const/4 v0, 0x4
    if-eq p0, v0, :t_gen
    const-string v1, "DIALOG"
    return-object v1
    :t_perm
    const-string v1, "PERM"
    return-object v1
    :t_confirm
    const-string v1, "CONFIRM"
    return-object v1
    :t_sys
    const-string v1, "SYSTEM_BLOCK"
    return-object v1
    :t_gen
    const-string v1, "GENERIC"
    return-object v1
.end method

.method private static appendDialogEvent(ILjava/lang/String;I)V
    .registers 10
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    sget v1, LControlMonkey;->sDlgLogN:I
    if-lez v1, :no_comma
    const-string v2, ","
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    :no_comma
    const-string v2, "{\"step\":"
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sCurStep:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v2, ",\"type\":\""
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-static {p0}, LControlMonkey;->dialogTypeName(I)Ljava/lang/String;
    move-result-object v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v2, "\",\"pkg\":\""
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sRootPkg:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v2, "\",\"sig\":\""
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sDlgSig:Ljava/lang/String;
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v2, "\",\"pageId\":"
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sCurPageId:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v2, ",\"count\":"
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sDlgCount:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v2, ",\"action\":\""
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, p1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v2, "\",\"ok\":"
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, p2}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v2, "}"
    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sDlgLog:Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sDlgLogN:I
    add-int/lit8 v1, v1, 0x1
    sput v1, LControlMonkey;->sDlgLogN:I
    return-void
.end method

.method private static a11yClickByTexts(Landroid/view/accessibility/AccessibilityNodeInfo;[Ljava/lang/String;)Z
    .registers 11
    if-eqz p0, :no
    array-length v0, p1
    const/4 v1, 0x0
    :ac_kw
    if-ge v1, v0, :no
    aget-object v2, p1, v1
    invoke-virtual {p0, v2}, Landroid/view/accessibility/AccessibilityNodeInfo;->findAccessibilityNodeInfosByText(Ljava/lang/String;)Ljava/util/List;
    move-result-object v3
    if-eqz v3, :ac_kwnext
    invoke-interface {v3}, Ljava/util/List;->size()I
    move-result v4
    const/4 v5, 0x0
    :ac_node
    if-ge v5, v4, :ac_kwnext
    invoke-interface {v3, v5}, Ljava/util/List;->get(I)Ljava/lang/Object;
    move-result-object v6
    check-cast v6, Landroid/view/accessibility/AccessibilityNodeInfo;
    if-eqz v6, :ac_nnext
    invoke-virtual {v6}, Landroid/view/accessibility/AccessibilityNodeInfo;->isClickable()Z
    move-result v7
    if-nez v7, :ac_chktext
    invoke-virtual {v6}, Landroid/view/accessibility/AccessibilityNodeInfo;->getClassName()Ljava/lang/CharSequence;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v7
    const-string v8, "Button"
    invoke-virtual {v7, v8}, Ljava/lang/String;->contains(Ljava/lang/CharSequence;)Z
    move-result v7
    if-eqz v7, :ac_nnext
    :ac_chktext
    invoke-virtual {v6}, Landroid/view/accessibility/AccessibilityNodeInfo;->getText()Ljava/lang/CharSequence;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v7
    invoke-virtual {v7, v2}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z
    move-result v7
    if-eqz v7, :ac_chkdesc
    goto :ac_ok
    :ac_chkdesc
    invoke-virtual {v6}, Landroid/view/accessibility/AccessibilityNodeInfo;->getContentDescription()Ljava/lang/CharSequence;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->cs(Ljava/lang/CharSequence;)Ljava/lang/String;
    move-result-object v7
    invoke-virtual {v7, v2}, Ljava/lang/String;->equalsIgnoreCase(Ljava/lang/String;)Z
    move-result v7
    if-eqz v7, :ac_nnext
    :ac_ok
    const/16 v7, 0x10
    invoke-virtual {v6, v7}, Landroid/view/accessibility/AccessibilityNodeInfo;->performAction(I)Z
    move-result v7
    if-eqz v7, :ac_nnext
    const/4 v7, 0x1
    return v7
    :ac_nnext
    add-int/lit8 v5, v5, 0x1
    goto :ac_node
    :ac_kwnext
    add-int/lit8 v1, v1, 0x1
    goto :ac_kw
    :no
    const/4 v7, 0x0
    return v7
.end method

.method private static popupAct(Landroid/view/accessibility/AccessibilityNodeInfo;Ljava/util/ArrayList;I)V
    .registers 16
    const/4 v0, 0x0
    const/4 v1, 0x0
    const/4 v6, 0x0
    sget v2, LControlMonkey;->sDlgCount:I
    const/4 v3, 0x4
    if-ge v2, v3, :esc_back
    const/4 v3, 0x3
    if-lt v2, v3, :normal_policy
    const-string v2, "DLG_FORCE_DISMISS"
    sget-object v6, LControlMonkey;->sKwCancel:[Ljava/lang/String;
    invoke-static {p1, v6}, LControlMonkey;->findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    move-result-object v0
    goto :do_action
    :normal_policy
    const/4 v3, 0x1
    if-eq p2, v3, :type_perm
    const/4 v3, 0x3
    if-eq p2, v3, :type_sys
    const/4 v3, 0x4
    if-eq p2, v3, :type_gen
    const-string v2, "DLG_FORCE_DISMISS"
    sget-object v6, LControlMonkey;->sKwCancel:[Ljava/lang/String;
    invoke-static {p1, v6}, LControlMonkey;->findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    move-result-object v0
    goto :do_action
    :type_perm
    const-string v2, "DLG_ALLOW"
    sget-object v6, LControlMonkey;->sKwAllow:[Ljava/lang/String;
    invoke-static {p1, v6}, LControlMonkey;->findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    move-result-object v0
    if-nez v0, :do_action
    const-string v2, "DLG_DISMISS"
    goto :do_action
    :type_sys
    const-string v2, "DLG_DISMISS"
    sget-object v6, LControlMonkey;->sKwWait:[Ljava/lang/String;
    invoke-static {p1, v6}, LControlMonkey;->findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    move-result-object v0
    if-nez v0, :do_action
    sget-object v6, LControlMonkey;->sKwClose:[Ljava/lang/String;
    invoke-static {p1, v6}, LControlMonkey;->findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    move-result-object v0
    goto :do_action
    :type_gen
    const-string v2, "DLG_DISMISS"
    sget-object v6, LControlMonkey;->sKwCancel:[Ljava/lang/String;
    invoke-static {p1, v6}, LControlMonkey;->findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    move-result-object v0
    if-nez v0, :do_action
    sget-object v6, LControlMonkey;->sKwOk:[Ljava/lang/String;
    invoke-static {p1, v6}, LControlMonkey;->findNodeByTexts(Ljava/util/ArrayList;[Ljava/lang/String;)LNodeInfo;
    move-result-object v0
    goto :do_action
    :do_action
    if-eqz v0, :do_back
    invoke-static {v0}, LControlMonkey;->markVisited(LNodeInfo;)V
    invoke-static {v0}, LControlMonkey;->markElemTried(LNodeInfo;)V
    const/4 v1, 0x0
    if-eqz p0, :tap_path
    if-eqz v6, :tap_path
    invoke-static {p0, v6}, LControlMonkey;->a11yClickByTexts(Landroid/view/accessibility/AccessibilityNodeInfo;[Ljava/lang/String;)Z
    move-result v1
    if-eqz v1, :tap_path
    invoke-static {v0}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v5
    goto :finish
    :tap_path
    invoke-static {v0}, LControlMonkey;->tapNode(LNodeInfo;)Z
    move-result v1
    if-eqz v1, :do_back
    invoke-static {v0}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v5
    goto :finish
    :esc_back
    const-string v2, "DLG_FORCE_DISMISS"
    goto :do_back
    :do_back
    invoke-static {}, LControlMonkey;->backKey()Z
    move-result v1
    const-string v5, "back"
    :finish
    sget v4, LControlMonkey;->sDialogs:I
    add-int/lit8 v4, v4, 0x1
    sput v4, LControlMonkey;->sDialogs:I
    invoke-static {p2, v2, v1}, LControlMonkey;->appendDialogEvent(ILjava/lang/String;I)V
    invoke-static {v2, v5, v1}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    return-void
.end method

.method private static writeDialogsJson()V
    .registers 4
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "["
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sDlgLog:Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, "]"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    const-string v2, "/data/local/tmp/ControlMonkey/dialogs.json"
    invoke-static {v2, v1}, LControlMonkey;->writeText(Ljava/lang/String;Ljava/lang/String;)V
    return-void
.end method


.method private static clampInt(III)I
    .registers 4
    if-ge p0, p1, :chk_hi
    move v0, p1
    return v0
    :chk_hi
    if-gt p0, p2, :use_hi
    move v0, p0
    return v0
    :use_hi
    move v0, p2
    return v0
.end method

.method private static countUntried(Ljava/util/ArrayList;)I
    .registers 8
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    const/4 v2, 0x0
    :cu_loop
    if-ge v2, v0, :cu_done
    invoke-virtual {p0, v2}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v3
    check-cast v3, LNodeInfo;
    invoke-static {v3}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v4
    if-eqz v4, :cu_next
    invoke-static {v3}, LControlMonkey;->triedElem(LNodeInfo;)I
    move-result v4
    if-nez v4, :cu_next
    add-int/lit8 v1, v1, 0x1
    :cu_next
    add-int/lit8 v2, v2, 0x1
    goto :cu_loop
    :cu_done
    return v1
.end method

.method private static hasScrollable(Ljava/util/ArrayList;)Z
    .registers 7
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v0
    const/4 v1, 0x0
    :hs_loop
    if-ge v1, v0, :hs_no
    invoke-virtual {p0, v1}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v2
    check-cast v2, LNodeInfo;
    iget-boolean v3, v2, LNodeInfo;->scrollable:Z
    if-eqz v3, :hs_next
    const/4 v4, 0x1
    return v4
    :hs_next
    add-int/lit8 v1, v1, 0x1
    goto :hs_loop
    :hs_no
    const/4 v4, 0x0
    return v4
.end method

.method private static adaptThresholds()V
    .registers 14
    sget-boolean v0, LControlMonkey;->sUseFastbot:Z
    if-eqz v0, :ret
    sget v0, LControlMonkey;->sSamePageStreak:I
    if-eqz v0, :do_adapt
    sget v0, LControlMonkey;->sCurStep:I
    const/16 v1, 0xa
    rem-int/lit8 v0, v0, 0xa
    if-eqz v0, :do_adapt
    goto :ret
    :do_adapt
    sget v0, LControlMonkey;->sSatSteps:I
    if-gtz v0, :ad_go
    sget v0, LControlMonkey;->sPageBudget:I
    if-gtz v0, :ad_go
    goto :ret
    :ad_go
    sget v0, LControlMonkey;->sCurPageId:I
    if-lez v0, :ret
    const/16 v1, 0x100
    if-ge v0, v1, :ret
    sget v1, LControlMonkey;->sBaseVisit:I
    sget v2, LControlMonkey;->sBaseTried:I
    sget v3, LControlMonkey;->sBaseScrollPct:I
    sget-object v4, LControlMonkey;->sPgSteps:[I
    aget v5, v4, v0
    sget-object v4, LControlMonkey;->sPgLastNew:[I
    aget v6, v4, v0
    const/4 v12, 0x0
    if-eqz v6, :ad_use_enter
    const/4 v12, 0x1
    goto :ad_have_mark
    :ad_use_enter
    sget-object v4, LControlMonkey;->sPgEnter:[I
    aget v6, v4, v0
    :ad_have_mark
    sget v7, LControlMonkey;->sCurStep:I
    add-int/lit8 v7, v7, 0x1
    sub-int v8, v7, v6
    sget v13, LControlMonkey;->sSatSteps:I
    if-gtz v13, :ad_half_calc
    const/16 v13, 0xa
    goto :ad_half_ready
    :ad_half_calc
    div-int/lit8 v13, v13, 0x2
    :ad_half_ready
    sget-object v4, LControlMonkey;->sPgUntried:[I
    aget v9, v4, v0
    const/4 v10, 0x5
    if-lt v5, v10, :chk_tight
    if-eqz v12, :chk_tight
    if-ge v8, v13, :chk_tight
    if-lez v1, :skip_rv
    add-int/lit8 v1, v1, 0x1
    const/4 v10, 0x2
    const/16 v11, 0x8
    invoke-static {v1, v10, v11}, LControlMonkey;->clampInt(III)I
    move-result v1
    :skip_rv
    if-lez v3, :apply
    add-int/lit8 v3, v3, -0xa
    const/4 v10, 0x0
    const/16 v11, 0x46
    invoke-static {v3, v10, v11}, LControlMonkey;->clampInt(III)I
    move-result v3
    goto :apply
    :chk_tight
    sget v10, LControlMonkey;->sSatSteps:I
    if-lez v10, :apply
    if-lt v8, v13, :apply
    if-lez v9, :apply
    if-lez v1, :skip_tv
    add-int/lit8 v1, v1, -0x1
    const/4 v10, 0x1
    const/16 v11, 0x8
    invoke-static {v1, v10, v11}, LControlMonkey;->clampInt(III)I
    move-result v1
    :skip_tv
    if-lez v2, :skip_tt
    add-int/lit8 v2, v2, -0x1
    const/4 v10, 0x1
    const/4 v11, 0x4
    invoke-static {v2, v10, v11}, LControlMonkey;->clampInt(III)I
    move-result v2
    :skip_tt
    if-lez v3, :apply
    add-int/lit8 v3, v3, 0x14
    const/4 v10, 0x0
    const/16 v11, 0x46
    invoke-static {v3, v10, v11}, LControlMonkey;->clampInt(III)I
    move-result v3
    :apply
    const/4 v10, 0x0
    sget v11, LControlMonkey;->sThrVisit:I
    if-eq v1, v11, :chk_tried_upd
    sput v1, LControlMonkey;->sThrVisit:I
    const/4 v10, 0x1
    :chk_tried_upd
    sget v11, LControlMonkey;->sThrTried:I
    if-eq v2, v11, :chk_scroll_upd
    sput v2, LControlMonkey;->sThrTried:I
    const/4 v10, 0x1
    :chk_scroll_upd
    sget v11, LControlMonkey;->sThrScrollPct:I
    if-eq v3, v11, :chk_changed
    sput v3, LControlMonkey;->sThrScrollPct:I
    const/4 v10, 0x1
    :chk_changed
    if-eqz v10, :ret
    sget v11, LControlMonkey;->sAdapts:I
    add-int/lit8 v11, v11, 0x1
    sput v11, LControlMonkey;->sAdapts:I
    new-instance v10, Ljava/lang/StringBuilder;
    invoke-direct {v10}, Ljava/lang/StringBuilder;-><init>()V
    const-string v11, "[ControlMonkey] ADAPT page="
    invoke-virtual {v10, v11}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v10, v0}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v11, " visit="
    invoke-virtual {v10, v11}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v10, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v11, " tried="
    invoke-virtual {v10, v11}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v10, v2}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v11, " scroll="
    invoke-virtual {v10, v11}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v10, v3}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v10}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v11
    invoke-static {v11}, LControlMonkey;->p(Ljava/lang/String;)V
    :ret
    return-void
.end method

.method private static updatePageStats(Ljava/util/ArrayList;)V
    .registers 14
    sget v0, LControlMonkey;->sCurPageId:I
    if-lez v0, :pg_ret
    const/16 v1, 0x100
    if-ge v0, v1, :pg_ret
    sget-object v1, LControlMonkey;->sVisited:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    sget v2, LControlMonkey;->sPrevVisitedSize:I
    if-le v1, v2, :no_vis_novel
    sget v3, LControlMonkey;->sLastActPageId:I
    if-lez v3, :upd_vis_size
    const/16 v4, 0x100
    if-ge v3, v4, :upd_vis_size
    sget-object v5, LControlMonkey;->sPgLastNew:[I
    sget v6, LControlMonkey;->sCurStep:I
    add-int/lit8 v6, v6, 0x1
    aput v6, v5, v3
    sget-object v5, LControlMonkey;->sPgDone:[I
    const/4 v6, 0x0
    aput v6, v5, v3
    :upd_vis_size
    sput v1, LControlMonkey;->sPrevVisitedSize:I
    :no_vis_novel
    sget v2, LControlMonkey;->sSamePageStreak:I
    if-nez v2, :no_page_change
    sget-object v5, LControlMonkey;->sPgSteps:[I
    const/4 v6, 0x0
    aput v6, v5, v0
    sget-object v5, LControlMonkey;->sPgEnter:[I
    sget v6, LControlMonkey;->sCurStep:I
    add-int/lit8 v6, v6, 0x1
    aput v6, v5, v0
    sget-object v5, LControlMonkey;->sPgLastNew:[I
    const/4 v6, 0x0
    aput v6, v5, v0
    const/4 v6, 0x0
    sput-object v6, LControlMonkey;->sReplayPage:Ljava/lang/String;
    sput v6, LControlMonkey;->sReplayCnt:I
    :no_page_change
    sget-object v9, LControlMonkey;->sPgSteps:[I
    aget v7, v9, v0
    add-int/lit8 v7, v7, 0x1
    aput v7, v9, v0
    invoke-static {p0}, LControlMonkey;->countUntried(Ljava/util/ArrayList;)I
    move-result v10
    sget-object v9, LControlMonkey;->sPgUntried:[I
    aput v10, v9, v0
    sget-object v5, LControlMonkey;->sPgLastNew:[I
    aget v7, v5, v0
    if-eqz v7, :pg_use_enter
    goto :pg_have_mark
    :pg_use_enter
    sget-object v5, LControlMonkey;->sPgEnter:[I
    aget v7, v5, v0
    :pg_have_mark
    sget v6, LControlMonkey;->sCurStep:I
    add-int/lit8 v6, v6, 0x1
    sub-int v11, v6, v7
    sget v7, LControlMonkey;->sPageBudget:I
    if-lez v7, :calc_budget
    sget-object v9, LControlMonkey;->sPgDone:[I
    aget v12, v9, v0
    if-eqz v12, :calc_budget
    div-int/lit8 v7, v7, 0x4
    const/4 v12, 0x4
    if-ge v7, v12, :calc_budget
    move v7, v12
    :calc_budget
    const/4 v12, 0x0
    sget v8, LControlMonkey;->sSatSteps:I
    if-gtz v8, :sched_proceed
    sget v8, LControlMonkey;->sPageBudget:I
    if-gtz v8, :sched_proceed
    goto :mode_ready
    :sched_proceed
    if-lez v7, :cg_untried
    sget-object v9, LControlMonkey;->sPgSteps:[I
    aget v8, v9, v0
    if-lt v8, v7, :cg_untried
    goto :set_escape
    :cg_untried
    if-gtz v10, :mode_ready
    invoke-static {p0}, LControlMonkey;->hasScrollable(Ljava/util/ArrayList;)Z
    move-result v8
    if-eqz v8, :cg_scroll
    const/4 v12, 0x1
    goto :mode_ready
    :cg_scroll
    sget v8, LControlMonkey;->sSatSteps:I
    if-lez v8, :mode_ready
    if-lt v11, v8, :mode_ready
    goto :set_escape
    :set_escape
    const/4 v12, 0x2
    :mode_ready
    sput v12, LControlMonkey;->sPageMode:I
    const/4 v8, 0x2
    if-ne v12, v8, :not_escape
    sget-object v9, LControlMonkey;->sPgDone:[I
    const/4 v8, 0x1
    aput v8, v9, v0
    sget v8, LControlMonkey;->sSatEscapes:I
    add-int/lit8 v8, v8, 0x1
    sput v8, LControlMonkey;->sSatEscapes:I
    :not_escape
    sput v0, LControlMonkey;->sLastActPageId:I
    sget v8, LControlMonkey;->sLogPage:I
    if-ne v0, v8, :do_log
    sget v8, LControlMonkey;->sLogMode:I
    if-eq v12, v8, :skip_log
    :do_log
    sput v0, LControlMonkey;->sLogPage:I
    sput v12, LControlMonkey;->sLogMode:I
    new-instance v4, Ljava/lang/StringBuilder;
    invoke-direct {v4}, Ljava/lang/StringBuilder;-><init>()V
    const-string v5, "[ControlMonkey] PAGE page="
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4, v0}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v5, " mode="
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4, v12}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v5, " steps="
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v5, LControlMonkey;->sPgSteps:[I
    aget v5, v5, v0
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v5, " untried="
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4, v10}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v5, " stale="
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4, v11}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v4}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->p(Ljava/lang/String;)V
    :skip_log
    invoke-static {}, LControlMonkey;->adaptThresholds()V
    return-void
    :pg_ret
    const/4 v1, 0x0
    sput v1, LControlMonkey;->sPageMode:I
    return-void
.end method


.method private static computeStableKey(Ljava/util/ArrayList;)V
    .registers 8
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v1
    const/4 v2, 0x0
    :ck_loop
    if-ge v2, v1, :ck_done
    invoke-virtual {p0, v2}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v3
    check-cast v3, LNodeInfo;
    iget-object v4, v3, LNodeInfo;->cls:Ljava/lang/String;
    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "|"
    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v4, v3, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "|"
    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    iget-object v4, v3, LNodeInfo;->rid:Ljava/lang/String;
    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, ";"
    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    add-int/lit8 v2, v2, 0x1
    goto :ck_loop
    :ck_done
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    invoke-virtual {v0}, Ljava/lang/String;->hashCode()I
    move-result v0
    invoke-static {v0}, Ljava/lang/Integer;->toHexString(I)Ljava/lang/String;
    move-result-object v0
    sput-object v0, LControlMonkey;->sCurStableKey:Ljava/lang/String;
    return-void
.end method

.method private static kindForLabel(Ljava/lang/String;)Ljava/lang/String;
    .registers 4
    if-eqz p0, :kf_null
    const-string v0, "TAP_NODE"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_tap
    const-string v0, "REPLAY_TAP"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_tap
    const-string v0, "FB_CLICK"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_tap
    const-string v0, "LONG_NODE"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_long
    const-string v0, "REPLAY_LONG"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_long
    const-string v0, "ESCAPE_LONG"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_long
    const-string v0, "FB_LONG_CLICK"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_long
    const-string v0, "SWIPE_NODE"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_swipe
    const-string v0, "REPLAY_SWIPE"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_swipe
    const-string v0, "BACK"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_back
    const-string v0, "ESCAPE_BACK"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_back
    const-string v0, "REPLAY_BACK"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_back
    const-string v0, "FB_BACK"
    invoke-virtual {v0, p0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :kf_back
    :kf_null
    const/4 v0, 0x0
    return-object v0
    :kf_tap
    const-string v0, "TAP"
    return-object v0
    :kf_long
    const-string v0, "LONG"
    return-object v0
    :kf_swipe
    const-string v0, "SWIPE"
    return-object v0
    :kf_back
    const-string v0, "BACK"
    return-object v0
.end method

.method private static setPendingAction()V
    .registers 8
    sget v0, LControlMonkey;->sLastOk:I
    if-eqz v0, :sp_clear
    sget-object v0, LControlMonkey;->sCurStableKey:Ljava/lang/String;
    if-eqz v0, :sp_ret
    sget-object v1, LControlMonkey;->sLastLabel:Ljava/lang/String;
    invoke-static {v1}, LControlMonkey;->kindForLabel(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v1
    if-eqz v1, :sp_clear
    const-string v2, "-"
    const-string v3, "TAP"
    invoke-virtual {v1, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v3
    if-eqz v3, :sp_try_long
    goto :sp_target
    :sp_try_long
    const-string v3, "LONG"
    invoke-virtual {v1, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v3
    if-eqz v3, :sp_try_swipe
    goto :sp_target
    :sp_try_swipe
    const-string v3, "SWIPE"
    invoke-virtual {v1, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v3
    if-eqz v3, :sp_have_target
    :sp_target
    sget-object v3, LControlMonkey;->sLastTarget:Ljava/lang/String;
    invoke-static {v3}, LControlMonkey;->validNodeTarget(Ljava/lang/String;)Z
    move-result v3
    if-eqz v3, :sp_clear
    sget-object v2, LControlMonkey;->sLastTargetKey:Ljava/lang/String;
    if-eqz v2, :sp_clear
    :sp_have_target
    sput-object v0, LControlMonkey;->sPendingSrc:Ljava/lang/String;
    sput-object v1, LControlMonkey;->sPendingKind:Ljava/lang/String;
    sput-object v2, LControlMonkey;->sPendingTarget:Ljava/lang/String;
    return-void
    :sp_clear
    const/4 v0, 0x0
    sput-object v0, LControlMonkey;->sPendingSrc:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingKind:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingTarget:Ljava/lang/String;
    :sp_ret
    return-void
.end method

.method private static recordTransition()V
    .registers 8
    sget-object v0, LControlMonkey;->sPendingSrc:Ljava/lang/String;
    if-eqz v0, :rt_ret
    sget-object v1, LControlMonkey;->sPendingKind:Ljava/lang/String;
    if-eqz v1, :rt_ret
    sget-object v2, LControlMonkey;->sCurStableKey:Ljava/lang/String;
    if-eqz v2, :rt_ret
    invoke-virtual {v2, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v3
    if-nez v3, :rt_clear
    new-instance v4, Ljava/lang/StringBuilder;
    invoke-direct {v4}, Ljava/lang/StringBuilder;-><init>()V
    invoke-virtual {v4, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v5, "|"
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v5, "|"
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v5, LControlMonkey;->sPendingTarget:Ljava/lang/String;
    invoke-virtual {v4, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v4}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v4
    sget-object v5, LControlMonkey;->sTrans:Ljava/util/HashMap;
    invoke-virtual {v5, v4}, Ljava/util/HashMap;->containsKey(Ljava/lang/Object;)Z
    move-result v6
    if-nez v6, :rt_put
    invoke-virtual {v5}, Ljava/util/HashMap;->size()I
    move-result v6
    const/16 v7, 0xc8
    if-ge v6, v7, :rt_clear
    :rt_put
    invoke-virtual {v5, v4, v2}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    :rt_clear
    const/4 v0, 0x0
    sput-object v0, LControlMonkey;->sPendingSrc:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingKind:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingTarget:Ljava/lang/String;
    :rt_ret
    return-void
.end method

.method private static findNodeByKey(Ljava/util/ArrayList;Ljava/lang/String;)LNodeInfo;
    .registers 12
    if-eqz p1, :fk_none
    invoke-virtual {p1}, Ljava/lang/String;->length()I
    move-result v0
    const/4 v1, 0x2
    if-lt v0, v1, :fk_none
    invoke-virtual {p0}, Ljava/util/ArrayList;->size()I
    move-result v2
    const-string v3, "R:"
    invoke-virtual {p1, v3}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z
    move-result v4
    if-eqz v4, :fk_chk_d
    const/4 v0, 0x2
    invoke-virtual {p1, v0}, Ljava/lang/String;->substring(I)Ljava/lang/String;
    move-result-object v1
    const/4 v3, 0x0
    :fk_rloop
    if-ge v3, v2, :fk_none
    invoke-virtual {p0, v3}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v4
    check-cast v4, LNodeInfo;
    iget-object v5, v4, LNodeInfo;->rid:Ljava/lang/String;
    invoke-virtual {v5, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v5
    if-eqz v5, :fk_rnext
    invoke-static {v4}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v6
    if-eqz v6, :fk_rnext
    return-object v4
    :fk_rnext
    add-int/lit8 v3, v3, 0x1
    goto :fk_rloop
    :fk_chk_d
    const-string v3, "D:"
    invoke-virtual {p1, v3}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z
    move-result v4
    if-eqz v4, :fk_chk_c
    const/4 v0, 0x2
    invoke-virtual {p1, v0}, Ljava/lang/String;->substring(I)Ljava/lang/String;
    move-result-object v1
    const/4 v3, 0x0
    :fk_dloop
    if-ge v3, v2, :fk_none
    invoke-virtual {p0, v3}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v4
    check-cast v4, LNodeInfo;
    iget-object v5, v4, LNodeInfo;->desc:Ljava/lang/String;
    invoke-virtual {v5, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v5
    if-eqz v5, :fk_dnext
    invoke-static {v4}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v6
    if-eqz v6, :fk_dnext
    return-object v4
    :fk_dnext
    add-int/lit8 v3, v3, 0x1
    goto :fk_dloop
    :fk_chk_c
    const-string v3, "C:"
    invoke-virtual {p1, v3}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z
    move-result v4
    if-eqz v4, :fk_none
    const/4 v0, 0x2
    invoke-virtual {p1, v0}, Ljava/lang/String;->substring(I)Ljava/lang/String;
    move-result-object v1
    const/4 v3, 0x0
    :fk_cloop
    if-ge v3, v2, :fk_none
    invoke-virtual {p0, v3}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v4
    check-cast v4, LNodeInfo;
    iget-object v5, v4, LNodeInfo;->cls:Ljava/lang/String;
    invoke-virtual {v5, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v5
    if-eqz v5, :fk_cnext
    invoke-static {v4}, LControlMonkey;->isCandidate(LNodeInfo;)Z
    move-result v6
    if-eqz v6, :fk_cnext
    return-object v4
    :fk_cnext
    add-int/lit8 v3, v3, 0x1
    goto :fk_cloop
    :fk_none
    const/4 v4, 0x0
    return-object v4
.end method

.method private static execReplay(Ljava/util/ArrayList;Ljava/lang/String;Ljava/lang/String;)I
    .registers 14
    const-string v0, "\\|"
    const/4 v3, 0x3
    invoke-virtual {p1, v0, v3}, Ljava/lang/String;->split(Ljava/lang/String;I)[Ljava/lang/String;
    move-result-object v0
    array-length v1, v0
    const/4 v2, 0x3
    if-lt v1, v2, :er_no
    const/4 v1, 0x1
    aget-object v1, v0, v1
    const/4 v2, 0x2
    aget-object v2, v0, v2
    const-string v3, "BACK"
    invoke-virtual {v3, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :er_chk_tap
    sget-boolean v3, LControlMonkey;->sFocused:Z
    if-eqz v3, :er_retry
    invoke-static {}, LControlMonkey;->backKey()Z
    move-result v5
    const-string v6, "REPLAY_BACK"
    const-string v7, "back"
    goto :er_done
    :er_chk_tap
    const-string v3, "TAP"
    invoke-virtual {v3, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-nez v4, :er_tap
    const-string v3, "LONG"
    invoke-virtual {v3, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-nez v4, :er_long
    const-string v3, "SWIPE"
    invoke-virtual {v3, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-nez v4, :er_swipe
    goto :er_no
    :er_tap
    invoke-static {p0, v2}, LControlMonkey;->findNodeByKey(Ljava/util/ArrayList;Ljava/lang/String;)LNodeInfo;
    move-result-object v3
    if-eqz v3, :er_no
    invoke-static {v3}, LControlMonkey;->markVisited(LNodeInfo;)V
    invoke-static {v3}, LControlMonkey;->markElemTried(LNodeInfo;)V
    invoke-static {v3}, LControlMonkey;->tapNode(LNodeInfo;)Z
    move-result v5
    invoke-static {v3}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v7
    const-string v6, "REPLAY_TAP"
    goto :er_done
    :er_long
    invoke-static {p0, v2}, LControlMonkey;->findNodeByKey(Ljava/util/ArrayList;Ljava/lang/String;)LNodeInfo;
    move-result-object v3
    if-eqz v3, :er_no
    invoke-static {v3}, LControlMonkey;->markVisited(LNodeInfo;)V
    invoke-static {v3}, LControlMonkey;->markElemTried(LNodeInfo;)V
    invoke-static {v3}, LControlMonkey;->longPressNode(LNodeInfo;)Z
    move-result v5
    invoke-static {v3}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v7
    const-string v6, "REPLAY_LONG"
    goto :er_done
    :er_swipe
    invoke-static {p0, v2}, LControlMonkey;->findNodeByKey(Ljava/util/ArrayList;Ljava/lang/String;)LNodeInfo;
    move-result-object v3
    if-eqz v3, :er_no
    invoke-static {v3}, LControlMonkey;->markVisited(LNodeInfo;)V
    invoke-static {v3}, LControlMonkey;->markElemTried(LNodeInfo;)V
    invoke-static {v3}, LControlMonkey;->swipeInNode(LNodeInfo;)Z
    move-result v5
    invoke-static {v3}, LControlMonkey;->nodeTarget(LNodeInfo;)Ljava/lang/String;
    move-result-object v7
    const-string v6, "REPLAY_SWIPE"
    :er_done
    sget v4, LControlMonkey;->sReplays:I
    add-int/lit8 v4, v4, 0x1
    sput v4, LControlMonkey;->sReplays:I
    sget-object v3, LControlMonkey;->sReplayPage:Ljava/lang/String;
    sget-object v4, LControlMonkey;->sCurStableKey:Ljava/lang/String;
    if-eqz v3, :er_reset_page
    invoke-virtual {v3, v4}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v8
    if-eqz v8, :er_reset_page
    sget v3, LControlMonkey;->sReplayCnt:I
    add-int/lit8 v3, v3, 0x1
    sput v3, LControlMonkey;->sReplayCnt:I
    goto :er_set
    :er_reset_page
    sput-object v4, LControlMonkey;->sReplayPage:Ljava/lang/String;
    const/4 v3, 0x1
    sput v3, LControlMonkey;->sReplayCnt:I
    :er_set
    invoke-static {v6, v7, v5}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    const/4 v3, 0x1
    return v3
    :er_retry
    const/4 v3, 0x2
    return v3
    :er_no
    const/4 v3, 0x0
    return v3
.end method

.method private static tryReplay(Ljava/util/ArrayList;)Z
    .registers 14
    sget v0, LControlMonkey;->sPageMode:I
    const/4 v1, 0x2
    if-eq v0, v1, :tr_trigger
    sget v0, LControlMonkey;->sSamePageStreak:I
    const/4 v1, 0x6
    if-ge v0, v1, :tr_trigger
    goto :tr_ret0
    :tr_trigger
    sget-object v0, LControlMonkey;->sCurStableKey:Ljava/lang/String;
    if-eqz v0, :tr_ret0
    sget-object v1, LControlMonkey;->sTrans:Ljava/util/HashMap;
    if-eqz v1, :tr_ret0
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v2
    if-lez v2, :tr_ret0
    sget-object v3, LControlMonkey;->sReplayPage:Ljava/lang/String;
    if-eqz v3, :tr_limit_ok
    invoke-virtual {v3, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v4
    if-eqz v4, :tr_limit_ok
    sget v3, LControlMonkey;->sReplayCnt:I
    const/4 v4, 0x2
    if-ge v3, v4, :tr_ret0
    :tr_limit_ok
    new-instance v3, Ljava/lang/StringBuilder;
    invoke-direct {v3}, Ljava/lang/StringBuilder;-><init>()V
    invoke-virtual {v3, v0}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v4, "|"
    invoke-virtual {v3, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v3}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v3
    invoke-virtual {v1}, Ljava/util/HashMap;->entrySet()Ljava/util/Set;
    move-result-object v4
    invoke-interface {v4}, Ljava/util/Set;->iterator()Ljava/util/Iterator;
    move-result-object v4
    const/4 v5, 0x0
    :tr_chk_loop
    invoke-interface {v4}, Ljava/util/Iterator;->hasNext()Z
    move-result v6
    if-eqz v6, :tr_chk_done
    invoke-interface {v4}, Ljava/util/Iterator;->next()Ljava/lang/Object;
    move-result-object v6
    check-cast v6, Ljava/util/Map$Entry;
    invoke-interface {v6}, Ljava/util/Map$Entry;->getKey()Ljava/lang/Object;
    move-result-object v7
    check-cast v7, Ljava/lang/String;
    invoke-virtual {v7, v3}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z
    move-result v8
    if-eqz v8, :tr_chk_next
    sget-object v8, LControlMonkey;->sTransTried:Ljava/util/HashSet;
    invoke-virtual {v8, v7}, Ljava/util/HashSet;->contains(Ljava/lang/Object;)Z
    move-result v8
    if-nez v8, :tr_chk_next
    invoke-interface {v6}, Ljava/util/Map$Entry;->getValue()Ljava/lang/Object;
    move-result-object v8
    check-cast v8, Ljava/lang/String;
    if-eqz v8, :tr_chk_next
    invoke-virtual {v8, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v8
    if-nez v8, :tr_chk_next
    const/4 v5, 0x1
    goto :tr_chk_done
    :tr_chk_next
    goto :tr_chk_loop
    :tr_chk_done
    if-nez v5, :tr_scan_start
    sget-object v6, LControlMonkey;->sTransTried:Ljava/util/HashSet;
    invoke-virtual {v6}, Ljava/util/HashSet;->iterator()Ljava/util/Iterator;
    move-result-object v6
    :tr_clr_loop
    invoke-interface {v6}, Ljava/util/Iterator;->hasNext()Z
    move-result v7
    if-eqz v7, :tr_scan_start
    invoke-interface {v6}, Ljava/util/Iterator;->next()Ljava/lang/Object;
    move-result-object v7
    check-cast v7, Ljava/lang/String;
    invoke-virtual {v7, v3}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z
    move-result v8
    if-eqz v8, :tr_clr_loop
    invoke-interface {v6}, Ljava/util/Iterator;->remove()V
    goto :tr_clr_loop
    :tr_scan_start
    invoke-virtual {v1}, Ljava/util/HashMap;->entrySet()Ljava/util/Set;
    move-result-object v4
    invoke-interface {v4}, Ljava/util/Set;->iterator()Ljava/util/Iterator;
    move-result-object v4
    :tr_loop
    invoke-interface {v4}, Ljava/util/Iterator;->hasNext()Z
    move-result v5
    if-eqz v5, :tr_ret0
    invoke-interface {v4}, Ljava/util/Iterator;->next()Ljava/lang/Object;
    move-result-object v5
    check-cast v5, Ljava/util/Map$Entry;
    invoke-interface {v5}, Ljava/util/Map$Entry;->getKey()Ljava/lang/Object;
    move-result-object v6
    check-cast v6, Ljava/lang/String;
    invoke-virtual {v6, v3}, Ljava/lang/String;->startsWith(Ljava/lang/String;)Z
    move-result v7
    if-eqz v7, :tr_loop
    sget-object v7, LControlMonkey;->sTransTried:Ljava/util/HashSet;
    invoke-virtual {v7, v6}, Ljava/util/HashSet;->contains(Ljava/lang/Object;)Z
    move-result v8
    if-nez v8, :tr_loop
    invoke-interface {v5}, Ljava/util/Map$Entry;->getValue()Ljava/lang/Object;
    move-result-object v8
    check-cast v8, Ljava/lang/String;
    if-eqz v8, :tr_loop
    invoke-virtual {v8, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v9
    if-nez v9, :tr_loop
    invoke-virtual {v7, v6}, Ljava/util/HashSet;->add(Ljava/lang/Object;)Z
    invoke-static {p0, v6, v8}, LControlMonkey;->execReplay(Ljava/util/ArrayList;Ljava/lang/String;Ljava/lang/String;)I
    move-result v9
    const/4 v10, 0x1
    if-ne v9, v10, :tr_not_exec
    const/4 v9, 0x1
    return v9
    :tr_not_exec
    const/4 v10, 0x2
    if-ne v9, v10, :tr_loop
    invoke-virtual {v7, v6}, Ljava/util/HashSet;->remove(Ljava/lang/Object;)Z
    goto :tr_loop
    :tr_ret0
    const/4 v9, 0x0
    return v9
.end method

.method private static readText(Ljava/lang/String;)Ljava/lang/String;
    .registers 6
    :rtry_start
    if-eqz p0, :rnull
    const/4 v0, 0x0
    new-array v0, v0, [Ljava/lang/String;
    invoke-static {p0, v0}, Ljava/nio/file/Paths;->get(Ljava/lang/String;[Ljava/lang/String;)Ljava/nio/file/Path;
    move-result-object v0
    invoke-static {v0}, Ljava/nio/file/Files;->readAllBytes(Ljava/nio/file/Path;)[B
    move-result-object v1
    new-instance v2, Ljava/lang/String;
    const-string v3, "UTF-8"
    invoke-direct {v2, v1, v3}, Ljava/lang/String;-><init>([BLjava/lang/String;)V
    return-object v2
    :rtry_end
    .catch Ljava/lang/Exception; {:rtry_start .. :rtry_end} :rcatch
    :rcatch
    move-exception v4
    :rnull
    const/4 v0, 0x0
    return-object v0
.end method

.method private static loadTransitions()V
    .registers 12
    const-string v0, "/data/local/tmp/ControlMonkey/transitions.txt"
    invoke-static {v0}, LControlMonkey;->readText(Ljava/lang/String;)Ljava/lang/String;
    move-result-object v0
    if-eqz v0, :lt_ret
    invoke-virtual {v0}, Ljava/lang/String;->trim()Ljava/lang/String;
    move-result-object v0
    invoke-virtual {v0}, Ljava/lang/String;->length()I
    move-result v1
    if-lez v1, :lt_ret
    const-string v1, "\\n"
    invoke-virtual {v0, v1}, Ljava/lang/String;->split(Ljava/lang/String;)[Ljava/lang/String;
    move-result-object v0
    array-length v1, v0
    const/4 v2, 0x0
    :lt_loop
    if-ge v2, v1, :lt_ret
    aget-object v3, v0, v2
    invoke-virtual {v3}, Ljava/lang/String;->trim()Ljava/lang/String;
    move-result-object v3
    const-string v4, "\\t"
    invoke-virtual {v3, v4}, Ljava/lang/String;->split(Ljava/lang/String;)[Ljava/lang/String;
    move-result-object v3
    array-length v4, v3
    const/4 v5, 0x4
    if-lt v4, v5, :lt_next
    sget-object v4, LControlMonkey;->sTrans:Ljava/util/HashMap;
    invoke-virtual {v4}, Ljava/util/HashMap;->size()I
    move-result v5
    const/16 v6, 0xc8
    if-ge v5, v6, :lt_next
    new-instance v5, Ljava/lang/StringBuilder;
    invoke-direct {v5}, Ljava/lang/StringBuilder;-><init>()V
    const/4 v6, 0x0
    aget-object v7, v3, v6
    invoke-virtual {v5, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v7, "|"
    invoke-virtual {v5, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const/4 v6, 0x1
    aget-object v7, v3, v6
    invoke-virtual {v5, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v7, "|"
    invoke-virtual {v5, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const/4 v6, 0x2
    aget-object v7, v3, v6
    invoke-virtual {v5, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v5}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v5
    const/4 v6, 0x3
    aget-object v6, v3, v6
    invoke-virtual {v4, v5, v6}, Ljava/util/HashMap;->put(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;
    :lt_next
    add-int/lit8 v2, v2, 0x1
    goto :lt_loop
    :lt_ret
    return-void
.end method

.method private static writeTransitions()V
    .registers 10
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    sget-object v1, LControlMonkey;->sTrans:Ljava/util/HashMap;
    if-eqz v1, :tw_done
    invoke-virtual {v1}, Ljava/util/HashMap;->entrySet()Ljava/util/Set;
    move-result-object v1
    invoke-interface {v1}, Ljava/util/Set;->iterator()Ljava/util/Iterator;
    move-result-object v1
    :tw_loop
    invoke-interface {v1}, Ljava/util/Iterator;->hasNext()Z
    move-result v2
    if-eqz v2, :tw_done
    invoke-interface {v1}, Ljava/util/Iterator;->next()Ljava/lang/Object;
    move-result-object v2
    check-cast v2, Ljava/util/Map$Entry;
    invoke-interface {v2}, Ljava/util/Map$Entry;->getKey()Ljava/lang/Object;
    move-result-object v3
    check-cast v3, Ljava/lang/String;
    const-string v4, "\\|"
    const/4 v5, 0x3
    invoke-virtual {v3, v4, v5}, Ljava/lang/String;->split(Ljava/lang/String;I)[Ljava/lang/String;
    move-result-object v3
    array-length v4, v3
    const/4 v5, 0x3
    if-lt v4, v5, :tw_next
    const/4 v4, 0x0
    aget-object v5, v3, v4
    invoke-virtual {v0, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const/16 v6, 0x9
    invoke-virtual {v0, v6}, Ljava/lang/StringBuilder;->append(C)Ljava/lang/StringBuilder;
    const/4 v4, 0x1
    aget-object v5, v3, v4
    invoke-virtual {v0, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const/16 v6, 0x9
    invoke-virtual {v0, v6}, Ljava/lang/StringBuilder;->append(C)Ljava/lang/StringBuilder;
    const/4 v4, 0x2
    aget-object v5, v3, v4
    invoke-virtual {v0, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const/16 v6, 0x9
    invoke-virtual {v0, v6}, Ljava/lang/StringBuilder;->append(C)Ljava/lang/StringBuilder;
    invoke-interface {v2}, Ljava/util/Map$Entry;->getValue()Ljava/lang/Object;
    move-result-object v5
    check-cast v5, Ljava/lang/String;
    invoke-virtual {v0, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const/16 v6, 0xa
    invoke-virtual {v0, v6}, Ljava/lang/StringBuilder;->append(C)Ljava/lang/StringBuilder;
    :tw_next
    goto :tw_loop
    :tw_done
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    const-string v1, "/data/local/tmp/ControlMonkey/transitions.txt"
    invoke-static {v1, v0}, LControlMonkey;->writeText(Ljava/lang/String;Ljava/lang/String;)V
    return-void
.end method


.method private static sanitizeKey(Ljava/lang/String;)Ljava/lang/String;
    .registers 8
    if-eqz p0, :sk_null
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    invoke-virtual {p0}, Ljava/lang/String;->length()I
    move-result v1
    const/4 v2, 0x0
    :sk_loop
    if-ge v2, v1, :sk_done
    invoke-virtual {p0, v2}, Ljava/lang/String;->charAt(I)C
    move-result v3
    const/16 v4, 0x7c
    if-eq v3, v4, :sk_rep
    const/16 v4, 0x9
    if-eq v3, v4, :sk_rep
    const/16 v4, 0xa
    if-eq v3, v4, :sk_rep
    const/16 v4, 0xd
    if-eq v3, v4, :sk_rep
    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(C)Ljava/lang/StringBuilder;
    goto :sk_next
    :sk_rep
    const/16 v4, 0x5f
    invoke-virtual {v0, v4}, Ljava/lang/StringBuilder;->append(C)Ljava/lang/StringBuilder;
    :sk_next
    add-int/lit8 v2, v2, 0x1
    goto :sk_loop
    :sk_done
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0
    return-object v0
    :sk_null
    const/4 v0, 0x0
    return-object v0
.end method

.method private static validNodeTarget(Ljava/lang/String;)Z
    .registers 4
    if-eqz p0, :vt_no
    const-string v0, "-"
    invoke-virtual {p0, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :vt_no
    const-string v0, "fb:rect"
    invoke-virtual {p0, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :vt_no
    const-string v0, "back"
    invoke-virtual {p0, v0}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :vt_no
    const/4 v1, 0x1
    return v1
    :vt_no
    const/4 v1, 0x0
    return v1
.end method

.method private static clearPending()V
    .registers 2
    const/4 v0, 0x0
    sput-object v0, LControlMonkey;->sPendingSrc:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingKind:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingTarget:Ljava/lang/String;
    return-void
.end method

.method private static writeSummaryJson()V
    .registers 6
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "{\"decider\":\""
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-boolean v1, LControlMonkey;->sUseFastbot:Z
    if-eqz v1, :js_heur
    const-string v1, "fastbot"
    goto :js_dec
    :js_heur
    const-string v1, "heuristic"
    :js_dec
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, "\",\"seed\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-wide v2, LControlMonkey;->sSeed:J
    invoke-virtual {v0, v2, v3}, Ljava/lang/StringBuilder;->append(J)Ljava/lang/StringBuilder;
    const-string v1, ",\"steps\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sStepsDone:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"ok\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sInjectedOk:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"fail\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sInjectedFail:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"empty\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sEmptyTree:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"uniqueNodes\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sVisited:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"pages\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sPages:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"rewakes\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sRewakes:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"hardResets\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sHardResets:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"dialogs\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sDialogs:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"dialogPages\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sDlgSeen:Ljava/util/HashSet;
    invoke-virtual {v1}, Ljava/util/HashSet;->size()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"satEscapes\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sSatEscapes:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"escapes\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sEscapes:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"adapts\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sAdapts:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"replays\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sReplays:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"transitions\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sTrans:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"thresholds\":{\"visit\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sThrVisit:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"tried\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sThrTried:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"scrollPct\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sThrScrollPct:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"satSteps\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sSatSteps:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, ",\"pageBudget\":"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sPageBudget:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, "}}"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    const-string v2, "/data/local/tmp/ControlMonkey/summary.json"
    invoke-static {v2, v1}, LControlMonkey;->writeText(Ljava/lang/String;Ljava/lang/String;)V
    return-void
.end method

.method private static fastbotAct(Landroid/view/accessibility/AccessibilityNodeInfo;Ljava/util/ArrayList;)Z
    .registers 6
    :fba_try_start
    invoke-static {p0, p1}, LControlMonkey;->fastbotActInner(Landroid/view/accessibility/AccessibilityNodeInfo;Ljava/util/ArrayList;)Z
    move-result v0
    goto :fba_ret
    :fba_try_end
    .catch Ljava/lang/Exception; {:fba_try_start .. :fba_try_end} :fba_catch
    :fba_ret
    return v0
    :fba_catch
    move-exception v3
    new-instance v1, Ljava/lang/StringBuilder;
    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V
    const-string v2, "[ControlMonkey] fastbotAct exception, fallback heuristic: "
    invoke-virtual {v1, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v1, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-static {v1}, LControlMonkey;->p(Ljava/lang/String;)V
    const/4 v0, 0x0
    return v0
.end method

.method private static fastbotActInner(Landroid/view/accessibility/AccessibilityNodeInfo;Ljava/util/ArrayList;)Z
    .registers 26
    move-object/from16 v0, p0
    move-object/from16 v1, p1
    invoke-static {v0}, LControlMonkey;->buildPageXml(Landroid/view/accessibility/AccessibilityNodeInfo;)Ljava/lang/String;
    move-result-object v13
    invoke-static {}, LControlMonkey;->pageActId()Ljava/lang/String;
    move-result-object v14
    invoke-static {v14, v13}, Lcom/bytedance/fastbot/AiClient;->getAction(Ljava/lang/String;Ljava/lang/String;)Lcom/android/commands/monkey/fastbot/client/Operate;
    move-result-object v2
    if-nez v2, :has_operate
    const/4 v15, 0x0
    return v15
    :has_operate
    iget-object v3, v2, Lcom/android/commands/monkey/fastbot/client/Operate;->act:Lcom/android/commands/monkey/fastbot/client/ActionType;
    if-nez v3, :has_act
    const/4 v15, 0x0
    return v15
    :has_act
    invoke-virtual {v3}, Ljava/lang/Enum;->name()Ljava/lang/String;
    move-result-object v3
    const/4 v4, 0x0
    const/4 v5, 0x0
    const/16 v6, 0x128
    const/16 v7, 0xf0
    iget-object v13, v2, Lcom/android/commands/monkey/fastbot/client/Operate;->pos:Ljava/util/List;
    if-eqz v13, :pos_done
    invoke-interface {v13}, Ljava/util/List;->size()I
    move-result v14
    const/4 v15, 0x4
    if-lt v14, v15, :pos_done
    const/4 v15, 0x0
    invoke-static {v13, v15}, LControlMonkey;->listInt(Ljava/util/List;I)I
    move-result v4
    const/4 v15, 0x1
    invoke-static {v13, v15}, LControlMonkey;->listInt(Ljava/util/List;I)I
    move-result v5
    const/4 v15, 0x2
    invoke-static {v13, v15}, LControlMonkey;->listInt(Ljava/util/List;I)I
    move-result v6
    const/4 v15, 0x3
    invoke-static {v13, v15}, LControlMonkey;->listInt(Ljava/util/List;I)I
    move-result v7
    :pos_done
    add-int v8, v4, v6
    div-int/lit8 v8, v8, 0x2
    add-int v9, v5, v7
    div-int/lit8 v9, v9, 0x2

    const-string v13, "CLICK"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :chk_click
    const-string v13, "FEED"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :chk_click
    const-string v13, "LONG_CLICK"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_long
    const-string v13, "SCROLL_TOP_DOWN"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_scroll_td
    const-string v13, "SCROLL_BOTTOM_UP"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_scroll_bu
    const-string v13, "SCROLL_LEFT_RIGHT"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_scroll_lr
    const-string v13, "SCROLL_RIGHT_LEFT"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_scroll_rl
    const-string v13, "SCROLL_BOTTOM_UP_N"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_scroll_bun
    const-string v13, "BACK"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_back
    const-string v13, "NOP"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_nop
    const-string v13, "FUZZ"
    invoke-virtual {v13, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v14
    if-nez v14, :do_fuzz
    const/4 v15, 0x0
    return v15

    :chk_click
    # P0 hybrid: block repeated clicks (visitCount >= 4 or triedElem >= 2) -> fallback heuristic
    invoke-static {v1, v8, v9}, LControlMonkey;->findNodeAt(Ljava/util/ArrayList;II)LNodeInfo;
    move-result-object v12
    invoke-static {v12}, LControlMonkey;->fbClickBlocked(LNodeInfo;)Z
    move-result v12
    if-eqz v12, :do_click
    const/4 v15, 0x0
    return v15

    :do_click
    invoke-static {v1, v8, v9}, LControlMonkey;->markPointTried(Ljava/util/ArrayList;II)Ljava/lang/String;
    move-result-object v11
    invoke-static {v4, v5, v6, v7}, LControlMonkey;->tapRect(IIII)Z
    move-result v12
    const-string v10, "FB_CLICK"
    goto :fb_done

    :do_long
    invoke-static {v1, v8, v9}, LControlMonkey;->markPointTried(Ljava/util/ArrayList;II)Ljava/lang/String;
    move-result-object v11
    invoke-static {v8, v9}, LControlMonkey;->longPress(II)Z
    move-result v12
    const-string v10, "FB_LONG_CLICK"
    goto :fb_done

    :do_scroll_td
    # P0 hybrid: 40% gate scroll while untried elements exist -> fallback heuristic
    invoke-static {v1}, LControlMonkey;->scrollGate(Ljava/util/ArrayList;)Z
    move-result v12
    if-nez v12, :fb_fallback
    const/4 v13, 0x0
    invoke-static {v4, v5, v6, v7, v13}, LControlMonkey;->fbSwipeRect(IIIII)Z
    move-result v12
    const-string v11, "fb:scroll"
    const-string v10, "FB_SCROLL_TD"
    goto :fb_done
    :do_scroll_bu
    # P0 hybrid: 40% gate scroll while untried elements exist -> fallback heuristic
    invoke-static {v1}, LControlMonkey;->scrollGate(Ljava/util/ArrayList;)Z
    move-result v12
    if-nez v12, :fb_fallback
    const/4 v13, 0x1
    invoke-static {v4, v5, v6, v7, v13}, LControlMonkey;->fbSwipeRect(IIIII)Z
    move-result v12
    const-string v11, "fb:scroll"
    const-string v10, "FB_SCROLL_BU"
    goto :fb_done
    :do_scroll_lr
    # P0 hybrid: 40% gate scroll while untried elements exist -> fallback heuristic
    invoke-static {v1}, LControlMonkey;->scrollGate(Ljava/util/ArrayList;)Z
    move-result v12
    if-nez v12, :fb_fallback
    const/4 v13, 0x2
    invoke-static {v4, v5, v6, v7, v13}, LControlMonkey;->fbSwipeRect(IIIII)Z
    move-result v12
    const-string v11, "fb:scroll"
    const-string v10, "FB_SCROLL_LR"
    goto :fb_done
    :do_scroll_rl
    # P0 hybrid: 40% gate scroll while untried elements exist -> fallback heuristic
    invoke-static {v1}, LControlMonkey;->scrollGate(Ljava/util/ArrayList;)Z
    move-result v12
    if-nez v12, :fb_fallback
    const/4 v13, 0x3
    invoke-static {v4, v5, v6, v7, v13}, LControlMonkey;->fbSwipeRect(IIIII)Z
    move-result v12
    const-string v11, "fb:scroll"
    const-string v10, "FB_SCROLL_RL"
    goto :fb_done
    :do_scroll_bun
    # P0 hybrid: 40% gate scroll while untried elements exist -> fallback heuristic
    invoke-static {v1}, LControlMonkey;->scrollGate(Ljava/util/ArrayList;)Z
    move-result v12
    if-nez v12, :fb_fallback
    const/4 v13, 0x1
    invoke-static {v4, v5, v6, v7, v13}, LControlMonkey;->fbSwipeRect(IIIII)Z
    move-result v12
    const/4 v13, 0x1
    invoke-static {v4, v5, v6, v7, v13}, LControlMonkey;->fbSwipeRect(IIIII)Z
    move-result v14
    and-int/2addr v12, v14
    const-string v11, "fb:scroll"
    const-string v10, "FB_SCROLL_BUN"
    goto :fb_done

    :do_back
    sget-boolean v13, LControlMonkey;->sFocused:Z
    if-eqz v13, :fb_back_na
    invoke-static {}, LControlMonkey;->backKey()Z
    move-result v12
    const-string v13, "BACK"
    invoke-static {v13}, LControlMonkey;->addTried(Ljava/lang/String;)V
    const-string v11, "back"
    const-string v10, "FB_BACK"
    goto :fb_done
    :fb_back_na
    :fb_fallback
    const/4 v15, 0x0
    return v15

    :do_nop
    const-string v10, "FB_NOP"
    const-string v11, "-"
    const/4 v12, 0x1
    goto :fb_done

    :do_fuzz
    const/4 v12, 0x1
    const/4 v13, 0x0
    sget-object v14, LControlMonkey;->sRandom:Ljava/util/Random;
    const/4 v15, 0x2
    invoke-virtual {v14, v15}, Ljava/util/Random;->nextInt(I)I
    move-result v14
    add-int/lit8 v14, v14, 0x2
    :fuzz_loop
    if-ge v13, v14, :fuzz_done
    and-int/lit8 v15, v13, 0x1
    if-nez v15, :fuzz_tap
    invoke-static {}, LControlMonkey;->globalGesture()Z
    move-result v15
    goto :fuzz_join
    :fuzz_tap
    invoke-static {}, LControlMonkey;->randTap()Z
    move-result v15
    :fuzz_join
    and-int/2addr v12, v15
    const-wide/16 v10, 0x190
    invoke-static {v10, v11}, Landroid/os/SystemClock;->sleep(J)V
    add-int/lit8 v13, v13, 0x1
    goto :fuzz_loop
    :fuzz_done
    const-string v10, "FB_FUZZ"
    const-string v11, "-"
    goto :fb_done

    :fb_done
    invoke-static {v10, v11, v12}, LControlMonkey;->setRes(Ljava/lang/String;Ljava/lang/String;I)V
    const/4 v15, 0x1
    return v15
.end method

# ---------------------------------------------------------------- main

.method public static main([Ljava/lang/String;)V
    .registers 24
    const/16 v0, 0xc8
    sput v0, LControlMonkey;->sMaxSteps:I
    const-wide/16 v0, 0x1f4
    sput-wide v0, LControlMonkey;->sThrottleMs:J
    const/16 v0, 0x14
    sput v0, LControlMonkey;->sGesturePct:I
    const-wide/16 v0, 0x0
    sput-wide v0, LControlMonkey;->sRuntimeMs:J
    const/16 v0, 0xc
    sput v0, LControlMonkey;->sMaxDepth:I
    const-wide/16 v0, 0x0
    sput-wide v0, LControlMonkey;->sSeed:J
    const/4 v0, 0x4
    sput v0, LControlMonkey;->sThrVisit:I
    const/4 v0, 0x2
    sput v0, LControlMonkey;->sThrTried:I
    const/16 v0, 0x28
    sput v0, LControlMonkey;->sThrScrollPct:I
    const/16 v0, 0x14
    sput v0, LControlMonkey;->sSatSteps:I
    const/16 v0, 0x28
    sput v0, LControlMonkey;->sPageBudget:I
    const/4 v0, 0x1
    sput-boolean v0, LControlMonkey;->sReplayOn:Z
    const/4 v0, 0x0
    sput-boolean v0, LControlMonkey;->sReplayLoad:Z
    move-object/from16 v2, p0
    array-length v1, v2
    if-lez v1, :a0
    const/4 v4, 0x0
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sMaxSteps:I
    :a0
    const/4 v4, 0x1
    if-le v1, v4, :a1
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    int-to-long v5, v0
    sput-wide v5, LControlMonkey;->sThrottleMs:J
    :a1
    const/4 v4, 0x2
    if-le v1, v4, :a2
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sGesturePct:I
    :a2
    const/4 v4, 0x3
    if-le v1, v4, :a3
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Long;->parseLong(Ljava/lang/String;)J
    move-result-wide v5
    sput-wide v5, LControlMonkey;->sSeed:J
    :a3
    const/4 v4, 0x4
    if-le v1, v4, :a4
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    int-to-long v5, v0
    const-wide/16 v7, 0x3c
    mul-long/2addr v5, v7
    const-wide/16 v7, 0x3e8
    mul-long/2addr v5, v7
    sput-wide v5, LControlMonkey;->sRuntimeMs:J
    :a4
    const/4 v4, 0x5
    if-le v1, v4, :a5
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sMaxDepth:I
    :a5
    const/4 v4, 0x6
    if-le v1, v4, :a6
    aget-object v3, v2, v4
    const-string v0, "fastbot"
    invoke-virtual {v0, v3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v0
    sput-boolean v0, LControlMonkey;->sUseFastbot:Z
    :a6
    const/4 v4, 0x7
    if-le v1, v4, :a7
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sThrVisit:I
    :a7
    const/16 v4, 0x8
    if-le v1, v4, :a8
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sThrTried:I
    :a8
    const/16 v4, 0x9
    if-le v1, v4, :a9
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sThrScrollPct:I
    :a9
    const/16 v4, 0xa
    if-le v1, v4, :a10
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sSatSteps:I
    :a10
    const/16 v4, 0xb
    if-le v1, v4, :a11
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    sput v0, LControlMonkey;->sPageBudget:I
    :a11
    const/16 v4, 0xc
    if-le v1, v4, :a12
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    const/4 v3, 0x0
    if-eqz v0, :a12_off
    const/4 v3, 0x1
    :a12_off
    sput-boolean v3, LControlMonkey;->sReplayOn:Z
    :a12
    const/16 v4, 0xd
    if-le v1, v4, :a13
    aget-object v3, v2, v4
    invoke-static {v3}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;)I
    move-result v0
    const/4 v3, 0x0
    if-eqz v0, :a13_off
    const/4 v3, 0x1
    :a13_off
    sput-boolean v3, LControlMonkey;->sReplayLoad:Z
    :a13
    sget v0, LControlMonkey;->sThrVisit:I
    sput v0, LControlMonkey;->sBaseVisit:I
    sget v0, LControlMonkey;->sThrTried:I
    sput v0, LControlMonkey;->sBaseTried:I
    sget v0, LControlMonkey;->sThrScrollPct:I
    sput v0, LControlMonkey;->sBaseScrollPct:I
    sget-wide v4, LControlMonkey;->sSeed:J
    const-wide/16 v6, 0x0
    cmp-long v0, v4, v6
    if-eqz v0, :noseed
    new-instance v0, Ljava/util/Random;
    invoke-direct {v0, v4, v5}, Ljava/util/Random;-><init>(J)V
    goto :setsrand
    :noseed
    new-instance v0, Ljava/util/Random;
    invoke-direct {v0}, Ljava/util/Random;-><init>()V
    :setsrand
    sput-object v0, LControlMonkey;->sRandom:Ljava/util/Random;
    new-instance v0, Ljava/util/HashMap;
    invoke-direct {v0}, Ljava/util/HashMap;-><init>()V
    sput-object v0, LControlMonkey;->sVisited:Ljava/util/HashMap;
    new-instance v0, Ljava/util/HashMap;
    invoke-direct {v0}, Ljava/util/HashMap;-><init>()V
    sput-object v0, LControlMonkey;->sPages:Ljava/util/HashMap;
    new-instance v0, Ljava/util/ArrayList;
    invoke-direct {v0}, Ljava/util/ArrayList;-><init>()V
    sput-object v0, LControlMonkey;->sPageLabels:Ljava/util/ArrayList;
    new-instance v0, Ljava/util/HashMap;
    invoke-direct {v0}, Ljava/util/HashMap;-><init>()V
    sput-object v0, LControlMonkey;->sTried:Ljava/util/HashMap;
    new-instance v0, Ljava/util/HashSet;
    invoke-direct {v0}, Ljava/util/HashSet;-><init>()V
    sput-object v0, LControlMonkey;->sDlgSeen:Ljava/util/HashSet;
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    sput-object v0, LControlMonkey;->sDlgLog:Ljava/lang/StringBuilder;
    const-string v0, ""
    sput-object v0, LControlMonkey;->sRootPkg:Ljava/lang/String;
    invoke-static {}, LControlMonkey;->initDlgKeywords()V
    const/16 v0, 0x100
    new-array v1, v0, [I
    sput-object v1, LControlMonkey;->sPgSteps:[I
    new-array v1, v0, [I
    sput-object v1, LControlMonkey;->sPgLastNew:[I
    new-array v1, v0, [I
    sput-object v1, LControlMonkey;->sPgEnter:[I
    new-array v1, v0, [I
    sput-object v1, LControlMonkey;->sPgDone:[I
    new-array v1, v0, [I
    sput-object v1, LControlMonkey;->sPgUntried:[I
    const/4 v0, 0x0
    sput-object v0, LControlMonkey;->sLastPage:Ljava/lang/String;
    sput v0, LControlMonkey;->sSamePageStreak:I
    sput v0, LControlMonkey;->sCurPageId:I
    sput-boolean v0, LControlMonkey;->sFocused:Z
    sput v0, LControlMonkey;->sGestureSeq:I
    sput v0, LControlMonkey;->sWinCount:I
    sput-object v0, LControlMonkey;->sDlgSig:Ljava/lang/String;
    sput v0, LControlMonkey;->sDlgCount:I
    sput v0, LControlMonkey;->sDialogs:I
    sput v0, LControlMonkey;->sDlgLogN:I
    sput v0, LControlMonkey;->sPageMode:I
    sput v0, LControlMonkey;->sSatEscapes:I
    sput v0, LControlMonkey;->sEscapes:I
    sput v0, LControlMonkey;->sAdapts:I
    sput v0, LControlMonkey;->sPrevVisitedSize:I
    sput v0, LControlMonkey;->sLastActPageId:I
    sput v0, LControlMonkey;->sLogPage:I
    sput v0, LControlMonkey;->sLogMode:I
    new-instance v0, Ljava/util/HashMap;
    invoke-direct {v0}, Ljava/util/HashMap;-><init>()V
    sput-object v0, LControlMonkey;->sTrans:Ljava/util/HashMap;
    new-instance v0, Ljava/util/HashSet;
    invoke-direct {v0}, Ljava/util/HashSet;-><init>()V
    sput-object v0, LControlMonkey;->sTransTried:Ljava/util/HashSet;
    const/4 v0, 0x0
    sput-object v0, LControlMonkey;->sCurStableKey:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingSrc:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingKind:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sPendingTarget:Ljava/lang/String;
    sput-object v0, LControlMonkey;->sReplayPage:Ljava/lang/String;
    sput v0, LControlMonkey;->sReplays:I
    sput v0, LControlMonkey;->sReplayCnt:I
    const-string v0, "[ControlMonkey] start: args=[steps throttleMs gesturePct seed runtimeMin depth decider clickVisit clickTried scrollGatePct satSteps pageBudget replay replayLoad]"
    invoke-static {v0}, LControlMonkey;->p(Ljava/lang/String;)V
    sget-boolean v0, LControlMonkey;->sReplayLoad:Z
    if-eqz v0, :no_rl
    invoke-static {}, LControlMonkey;->loadTransitions()V
    :no_rl
    invoke-static {}, LControlMonkey;->connect()V
    sget-boolean v0, LControlMonkey;->sUseFastbot:Z
    if-eqz v0, :no_fb_init
    invoke-static {}, LControlMonkey;->fbInit()V
    :no_fb_init
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v0
    sput-wide v0, LControlMonkey;->sStartTime:J
    const/4 v12, 0x0
    const/4 v13, 0x0
    :loop
    sget v0, LControlMonkey;->sMaxSteps:I
    if-lez v0, :body
    if-lt v12, v0, :body
    goto :done
    :body
    sput v12, LControlMonkey;->sCurStep:I
    sget-wide v17, LControlMonkey;->sRuntimeMs:J
    const-wide/16 v19, 0x0
    cmp-long v0, v17, v19
    if-gtz v0, :chk_runtime
    goto :run_ok
    :chk_runtime
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v19
    sget-wide v21, LControlMonkey;->sStartTime:J
    sub-long v19, v19, v21
    cmp-long v0, v19, v17
    if-ltz v0, :run_ok
    goto :done
    :run_ok
    invoke-static {}, LControlMonkey;->getRoot2()Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v4
    if-nez v4, :have_root
    sget v0, LControlMonkey;->sEmptyTree:I
    add-int/lit8 v0, v0, 0x1
    sput v0, LControlMonkey;->sEmptyTree:I
    add-int/lit8 v13, v13, 0x1
    const/4 v1, 0x3
    if-ne v13, v1, :no_rewake
    invoke-static {}, LControlMonkey;->isDisplay2On()Z
    move-result v0
    if-nez v0, :no_rewake
    sget v0, LControlMonkey;->sRewakes:I
    add-int/lit8 v0, v0, 0x1
    sput v0, LControlMonkey;->sRewakes:I
    const-string v0, "action=REWAKE (send REAR_GESTURE_KEY)"
    invoke-static {v0}, LControlMonkey;->p(Ljava/lang/String;)V
    invoke-static {}, LControlMonkey;->tryWake()V
    invoke-static {}, LControlMonkey;->clearPending()V
    :no_rewake
    const/4 v1, 0x5
    if-lt v13, v1, :no_hreset
    const/4 v13, 0x0
    sget v0, LControlMonkey;->sHardResets:I
    add-int/lit8 v0, v0, 0x1
    sput v0, LControlMonkey;->sHardResets:I
    const-string v0, "action=HARD_RESET (force-stop camera + cancel touch)"
    invoke-static {v0}, LControlMonkey;->p(Ljava/lang/String;)V
    invoke-static {}, LControlMonkey;->hardReset()V
    invoke-static {}, LControlMonkey;->clearPending()V
    :no_hreset
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "step="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v12}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " action=SKIP_NO_WINDOW"
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-static {v1}, LControlMonkey;->p(Ljava/lang/String;)V
    add-int/lit8 v12, v12, 0x1
    sget-wide v0, LControlMonkey;->sThrottleMs:J
    sget-object v2, LControlMonkey;->sRandom:Ljava/util/Random;
    const/16 v3, 0x96
    invoke-virtual {v2, v3}, Ljava/util/Random;->nextInt(I)I
    move-result v2
    int-to-long v14, v2
    add-long v0, v0, v14
    const-wide/16 v14, 0x15e
    cmp-long v2, v0, v14
    if-ltz v2, :clamp1
    goto :do_sleep1
    :clamp1
    move-wide v0, v14
    :do_sleep1
    invoke-static {v0, v1}, Landroid/os/SystemClock;->sleep(J)V
    goto :loop
    :have_root
    const/4 v13, 0x0
    new-instance v5, Ljava/util/ArrayList;
    invoke-direct {v5}, Ljava/util/ArrayList;-><init>()V
    const/4 v0, 0x0
    invoke-static {v4, v0, v5}, LControlMonkey;->collectNodes(Landroid/view/accessibility/AccessibilityNodeInfo;ILjava/util/ArrayList;)V
    invoke-virtual {v5}, Ljava/util/ArrayList;->size()I
    move-result v6
    sget-object v7, LControlMonkey;->sPages:Ljava/util/HashMap;
    invoke-virtual {v7}, Ljava/util/HashMap;->size()I
    move-result v7
    invoke-static {v5}, LControlMonkey;->beginPage(Ljava/util/ArrayList;)I
    move-result v0
    sget-object v1, LControlMonkey;->sPages:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    if-eq v1, v7, :no_page_xml
    invoke-static {v4}, LControlMonkey;->buildPageXml(Landroid/view/accessibility/AccessibilityNodeInfo;)Ljava/lang/String;
    move-result-object v2
    invoke-static {v0, v2}, LControlMonkey;->savePageXml(ILjava/lang/String;)V
    :no_page_xml
    invoke-static {v5}, LControlMonkey;->computeStableKey(Ljava/util/ArrayList;)V
    invoke-static {}, LControlMonkey;->recordTransition()V
    invoke-static {v5}, LControlMonkey;->detectDialog(Ljava/util/ArrayList;)I
    move-result v0
    if-eqz v0, :no_dlg
    invoke-static {}, LControlMonkey;->registerDialog()V
    const/4 v1, 0x2
    if-ne v0, v1, :dlg_popup
    sget v1, LControlMonkey;->sDlgCount:I
    const/4 v2, 0x3
    if-ge v1, v2, :dlg_popup
    goto :normal_choose
    :dlg_popup
    const/4 v1, 0x0
    sput v1, LControlMonkey;->sPageMode:I
    invoke-static {v4, v5, v0}, LControlMonkey;->popupAct(Landroid/view/accessibility/AccessibilityNodeInfo;Ljava/util/ArrayList;I)V
    sget-object v1, LControlMonkey;->sVisited:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    sput v1, LControlMonkey;->sPrevVisitedSize:I
    goto :heur_skip
    :no_dlg
    const/4 v1, 0x0
    sput-object v1, LControlMonkey;->sDlgSig:Ljava/lang/String;
    sput v1, LControlMonkey;->sDlgCount:I
    :normal_choose
    invoke-static {v5}, LControlMonkey;->updatePageStats(Ljava/util/ArrayList;)V
    sget-boolean v1, LControlMonkey;->sReplayOn:Z
    if-eqz v1, :no_replay
    invoke-static {v5}, LControlMonkey;->tryReplay(Ljava/util/ArrayList;)Z
    move-result v1
    if-nez v1, :heur_skip
    :no_replay
    sget v1, LControlMonkey;->sPageMode:I
    const/4 v2, 0x2
    if-eq v1, v2, :sched_escape
    const/4 v1, 0x0
    sget-boolean v2, LControlMonkey;->sUseFastbot:Z
    if-eqz v2, :fb_done
    invoke-static {v4, v5}, LControlMonkey;->fastbotAct(Landroid/view/accessibility/AccessibilityNodeInfo;Ljava/util/ArrayList;)Z
    move-result v1
    :fb_done
    if-nez v1, :heur_skip
    invoke-static {v5}, LControlMonkey;->chooseAndAct(Ljava/util/ArrayList;)V
    goto :heur_skip
    :sched_escape
    const/4 v1, 0x6
    sput v1, LControlMonkey;->sSamePageStreak:I
    invoke-static {v5}, LControlMonkey;->chooseAndAct(Ljava/util/ArrayList;)V
    :heur_skip
    sget-object v8, LControlMonkey;->sLastLabel:Ljava/lang/String;
    sget-object v9, LControlMonkey;->sLastTarget:Ljava/lang/String;
    sget v10, LControlMonkey;->sLastOk:I
    invoke-static {}, LControlMonkey;->setPendingAction()V
    :action_done
    sget v0, LControlMonkey;->sStepsDone:I
    add-int/lit8 v0, v0, 0x1
    sput v0, LControlMonkey;->sStepsDone:I
    if-eqz v10, :fail_inc
    sget v0, LControlMonkey;->sInjectedOk:I
    add-int/lit8 v0, v0, 0x1
    sput v0, LControlMonkey;->sInjectedOk:I
    goto :cnt_done
    :fail_inc
    sget v0, LControlMonkey;->sInjectedFail:I
    add-int/lit8 v0, v0, 0x1
    sput v0, LControlMonkey;->sInjectedFail:I
    :cnt_done
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "step="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v12}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " action="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v8}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, " ok="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v10}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " nodes="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v6}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " unique="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sVisited:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " target="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v9}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v1, " mode="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sPageMode:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-static {v1}, LControlMonkey;->p(Ljava/lang/String;)V
    add-int/lit8 v12, v12, 0x1
    sget-wide v0, LControlMonkey;->sThrottleMs:J
    sget-object v2, LControlMonkey;->sRandom:Ljava/util/Random;
    const/16 v3, 0x96
    invoke-virtual {v2, v3}, Ljava/util/Random;->nextInt(I)I
    move-result v2
    int-to-long v14, v2
    add-long v0, v0, v14
    const-wide/16 v14, 0x15e
    cmp-long v2, v0, v14
    if-ltz v2, :clamp2
    goto :do_sleep2
    :clamp2
    move-wide v0, v14
    :do_sleep2
    invoke-static {v0, v1}, Landroid/os/SystemClock;->sleep(J)V
    goto :loop
    :done
    new-instance v0, Ljava/lang/StringBuilder;
    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V
    const-string v1, "SUMMARY steps="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sStepsDone:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " ok="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sInjectedOk:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " fail="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sInjectedFail:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " empty="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sEmptyTree:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " uniqueNodes="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sVisited:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " pages="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget-object v1, LControlMonkey;->sPages:Ljava/util/HashMap;
    invoke-virtual {v1}, Ljava/util/HashMap;->size()I
    move-result v1
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " rewakes="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sRewakes:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v1, " hardResets="
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    sget v1, LControlMonkey;->sHardResets:I
    invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1
    invoke-static {v1}, LControlMonkey;->p(Ljava/lang/String;)V
    sget-object v0, LControlMonkey;->sPageLabels:Ljava/util/ArrayList;
    invoke-virtual {v0}, Ljava/util/ArrayList;->size()I
    move-result v1
    new-instance v2, Ljava/lang/StringBuilder;
    invoke-direct {v2}, Ljava/lang/StringBuilder;-><init>()V
    const-string v3, "PAGES n="
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2, v1}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v3
    invoke-static {v3}, LControlMonkey;->p(Ljava/lang/String;)V
    const/4 v2, 0x0
    :ploop
    if-ge v2, v1, :pdone
    new-instance v3, Ljava/lang/StringBuilder;
    invoke-direct {v3}, Ljava/lang/StringBuilder;-><init>()V
    const-string v4, "  page#"
    invoke-virtual {v3, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    add-int/lit8 v5, v2, 0x1
    invoke-virtual {v3, v5}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    const-string v4, ": "
    invoke-virtual {v3, v4}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v0, v2}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;
    move-result-object v5
    check-cast v5, Ljava/lang/String;
    invoke-virtual {v3, v5}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v3}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v5
    invoke-static {v5}, LControlMonkey;->p(Ljava/lang/String;)V
    add-int/lit8 v2, v2, 0x1
    goto :ploop
    :pdone
    sget-object v0, LControlMonkey;->sVisited:Ljava/util/HashMap;
    invoke-virtual {v0}, Ljava/util/HashMap;->entrySet()Ljava/util/Set;
    move-result-object v0
    invoke-interface {v0}, Ljava/util/Set;->iterator()Ljava/util/Iterator;
    move-result-object v0
    :eloop
    invoke-interface {v0}, Ljava/util/Iterator;->hasNext()Z
    move-result v1
    if-eqz v1, :edone
    invoke-interface {v0}, Ljava/util/Iterator;->next()Ljava/lang/Object;
    move-result-object v2
    check-cast v2, Ljava/util/Map$Entry;
    invoke-interface {v2}, Ljava/util/Map$Entry;->getKey()Ljava/lang/Object;
    move-result-object v3
    check-cast v3, Ljava/lang/String;
    invoke-interface {v2}, Ljava/util/Map$Entry;->getValue()Ljava/lang/Object;
    move-result-object v4
    check-cast v4, Ljava/lang/Integer;
    invoke-virtual {v4}, Ljava/lang/Integer;->intValue()I
    move-result v5
    new-instance v6, Ljava/lang/StringBuilder;
    invoke-direct {v6}, Ljava/lang/StringBuilder;-><init>()V
    const-string v7, "  elem: "
    invoke-virtual {v6, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v6, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    const-string v7, " x"
    invoke-virtual {v6, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v6, v5}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    invoke-virtual {v6}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v7
    invoke-static {v7}, LControlMonkey;->p(Ljava/lang/String;)V
    goto :eloop
    :edone
    invoke-static {}, LControlMonkey;->writeSummaryJson()V
    invoke-static {}, LControlMonkey;->writeDialogsJson()V
    invoke-static {}, LControlMonkey;->writeTransitions()V
    const/4 v0, 0x0
    invoke-static {v0}, Ljava/lang/System;->exit(I)V
    return-void
.end method
