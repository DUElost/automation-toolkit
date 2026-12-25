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
    if-le v2, v3, :notdigit
    goto :next
    :notdigit
    const/16 v3, 0x3a
    if-ne v2, v3, :next
    const/16 v3, 0x20
    if-ne v2, v3, :next
    const/16 v3, 0x2e
    if-ne v2, v3, :next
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
    if-lez v0, :tried_ok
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
    if-le v6, v5, :xok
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
    if-le v7, v6, :yok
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
    .registers 8
    sget-object v0, LControlMonkey;->sUi:Landroid/app/UiAutomation;
    invoke-virtual {v0}, Landroid/app/UiAutomation;->getWindowsOnAllDisplays()Landroid/util/SparseArray;
    move-result-object v1
    const/4 v2, 0x2
    invoke-virtual {v1, v2}, Landroid/util/SparseArray;->get(I)Ljava/lang/Object;
    move-result-object v3
    check-cast v3, Ljava/util/List;
    if-eqz v3, :null
    invoke-interface {v3}, Ljava/util/List;->size()I
    move-result v4
    if-lez v4, :null
    const/4 v5, 0x0
    invoke-interface {v3, v5}, Ljava/util/List;->get(I)Ljava/lang/Object;
    move-result-object v6
    check-cast v6, Landroid/view/accessibility/AccessibilityWindowInfo;
    invoke-virtual {v6}, Landroid/view/accessibility/AccessibilityWindowInfo;->isFocused()Z
    move-result v5
    sput-boolean v5, LControlMonkey;->sFocused:Z
    invoke-virtual {v6}, Landroid/view/accessibility/AccessibilityWindowInfo;->getRoot()Landroid/view/accessibility/AccessibilityNodeInfo;
    move-result-object v7
    return-object v7
    :null
    const/4 v5, 0x0
    sput-boolean v5, LControlMonkey;->sFocused:Z
    const/4 v7, 0x0
    return-object v7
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
    invoke-static {}, Landroid/app/ActivityThread;->systemMain()Landroid/app/ActivityThread;
    move-result-object v0
    invoke-virtual {v0}, Landroid/app/ActivityThread;->getSystemContext()Landroid/app/ContextImpl;
    move-result-object v1
    check-cast v1, Landroid/content/Context;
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
    .registers 6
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
    const/4 v0, 0x0
    sput-object v0, LControlMonkey;->sLastPage:Ljava/lang/String;
    sput v0, LControlMonkey;->sSamePageStreak:I
    sput v0, LControlMonkey;->sCurPageId:I
    sput-boolean v0, LControlMonkey;->sFocused:Z
    sput v0, LControlMonkey;->sGestureSeq:I
    const-string v0, "[ControlMonkey] start: args=[steps throttleMs gesturePct seed runtimeMin depth]"
    invoke-static {v0}, LControlMonkey;->p(Ljava/lang/String;)V
    invoke-static {}, LControlMonkey;->connect()V
    invoke-static {}, Landroid/os/SystemClock;->uptimeMillis()J
    move-result-wide v0
    sput-wide v0, LControlMonkey;->sStartTime:J
    const/4 v12, 0x0
    const/4 v13, 0x0
    :loop
    sget v0, LControlMonkey;->sMaxSteps:I
    if-lt v12, v0, :body
    goto :done
    :body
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
    if-lt v13, v1, :no_rewake
    invoke-static {}, LControlMonkey;->isDisplay2On()Z
    move-result v0
    if-nez v0, :no_rewake
    const/4 v13, 0x0
    sget v0, LControlMonkey;->sRewakes:I
    add-int/lit8 v0, v0, 0x1
    sput v0, LControlMonkey;->sRewakes:I
    const-string v0, "action=REWAKE (send REAR_GESTURE_KEY)"
    invoke-static {v0}, LControlMonkey;->p(Ljava/lang/String;)V
    invoke-static {}, LControlMonkey;->tryWake()V
    :no_rewake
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
    invoke-static {v5}, LControlMonkey;->beginPage(Ljava/util/ArrayList;)I
    move-result v0
    invoke-static {v5}, LControlMonkey;->chooseAndAct(Ljava/util/ArrayList;)V
    sget-object v8, LControlMonkey;->sLastLabel:Ljava/lang/String;
    sget-object v9, LControlMonkey;->sLastTarget:Ljava/lang/String;
    sget v10, LControlMonkey;->sLastOk:I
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
    const/4 v0, 0x0
    invoke-static {v0}, Ljava/lang/System;->exit(I)V
    return-void
.end method
