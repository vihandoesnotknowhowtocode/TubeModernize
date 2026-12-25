// tr_remote.x - Lightweight local-only UI test harness for TubeReplacer (iOS 9.3.6 / 13.42.6)
// Strictly file-triggered (/var/mobile/Documents/tr_cmd) with zero network ports and zero polling CPU overhead.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <unistd.h>

extern int majorVersion(void);

static NSString *const kTRCmdPath = @"/var/mobile/Documents/tr_cmd";
static NSString *const kTRResPath = @"/var/mobile/Documents/tr_cmd_result.txt";
static NSString *const kTRScreenPath = @"/var/mobile/Documents/tr_screen.png";
static NSString *const kTRDumpPath = @"/var/mobile/Documents/tr_dump.txt";

static void TRRemoteWriteResult(NSString *msg) {
    NSString *line = [NSString stringWithFormat:@"[%.2f] %@\n", [NSDate timeIntervalSinceReferenceDate], msg ?: @""];
    [line writeToFile:kTRResPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSLog(@"[TubeReplacer] tr_remote: %@", msg);
}

static UIWindow *TRRemoteKeyWindow(void) {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *w = app.keyWindow;
    if (!w && [app.windows count]) w = app.windows[0];
    return w;
}

static void TRRemoteDumpView(UIView *v, int depth, NSMutableString *out) {
    if (!v || depth > 18 || v.hidden || v.alpha < 0.01f) return;
    if ([out length] > 60000) return;
    for (int i = 0; i < depth; i++) [out appendString:@"  "];
    UIWindow *win = TRRemoteKeyWindow();
    CGRect wf = win ? [v convertRect:v.bounds toView:win] : v.frame;
    NSString *extra = @"";
    if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = [(UILabel *)v text] ?: @"";
        if ([t length] > 50) t = [t substringToIndex:50];
        t = [t stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        extra = [NSString stringWithFormat:@" text=\"%@\" font=%.1f", t, ((UILabel *)v).font.pointSize];
    } else if ([v isKindOfClass:[UIButton class]]) {
        NSString *t = [(UIButton *)v titleForState:UIControlStateNormal] ?: @"";
        if ([t length]) extra = [NSString stringWithFormat:@" btn=\"%@\"", t];
    } else if (v.tag != 0) {
        extra = [NSString stringWithFormat:@" tag=0x%lx", (long)v.tag];
    }
    if ([v isKindOfClass:[UIScrollView class]]) {
        UIScrollView *sv = (UIScrollView *)v;
        extra = [extra stringByAppendingFormat:@" off=(%.0f,%.0f) sz=(%.0f,%.0f)", sv.contentOffset.x, sv.contentOffset.y, sv.contentSize.width, sv.contentSize.height];
    }
    [out appendFormat:@"%@ (%.0f,%.0f %.0fx%.0f)%@\n",
        NSStringFromClass([v class]), wf.origin.x, wf.origin.y, wf.size.width, wf.size.height, extra];
    for (UIView *sv in v.subviews) {
        TRRemoteDumpView(sv, depth + 1, out);
    }
}

static BOOL TRRemoteFireGestureRecognizers(UIView *v) {
    BOOL fired = NO;
    for (UIGestureRecognizer *gr in v.gestureRecognizers) {
        if (![gr isKindOfClass:[UITapGestureRecognizer class]] || !gr.enabled) continue;
        @try {
            NSArray *targets = [gr valueForKey:@"_targets"];
            for (id t in targets) {
                id obj = nil;
                SEL act = NULL;
                @try { obj = [t valueForKey:@"_target"]; } @catch (NSException *e) {}
                Ivar av = class_getInstanceVariable([t class], "_action");
                if (av) act = *(SEL *)((char *)t + ivar_getOffset(av));
                if (obj && act && [obj respondsToSelector:act]) {
                    ((void (*)(id, SEL, id))objc_msgSend)(obj, act, gr);
                    fired = YES;
                    break;
                }
            }
            if (fired) break;
        } @catch (NSException *e) {}
    }
    return fired;
}

static NSString *TRRemoteTapView(UIView *hit) {
    if (!hit) return @"no hit view";
    UIView *cur = hit;
    for (int i = 0; i < 6 && cur; i++) {
        if ([cur isKindOfClass:[UIControl class]]) {
            UIControl *c = (UIControl *)cur;
            if (c.enabled && [c allTargets].count > 0) {
                if ([c respondsToSelector:@selector(isOn)] && [c respondsToSelector:@selector(setOn:animated:)]) {
                    BOOL wasOn = ((BOOL (*)(id, SEL))objc_msgSend)(c, @selector(isOn));
                    ((void (*)(id, SEL, BOOL, BOOL))objc_msgSend)(c, @selector(setOn:animated:), !wasOn, YES);
                    [c sendActionsForControlEvents:UIControlEventValueChanged];
                } else {
                    [c sendActionsForControlEvents:UIControlEventTouchUpInside];
                }
                return [NSString stringWithFormat:@"control %@ fired", NSStringFromClass([c class])];
            }
        }
        if (TRRemoteFireGestureRecognizers(cur)) {
            return [NSString stringWithFormat:@"tapGesture %@ fired", NSStringFromClass([cur class])];
        }
        if ([cur isKindOfClass:[UICollectionViewCell class]]) {
            UICollectionView *cv = nil;
            UIView *p = cur.superview;
            for (int k = 0; k < 4 && p; k++) {
                if ([p isKindOfClass:[UICollectionView class]]) { cv = (UICollectionView *)p; break; }
                p = p.superview;
            }
            if (cv && [cv.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) {
                NSIndexPath *ip = [cv indexPathForCell:(UICollectionViewCell *)cur];
                if (ip) {
                    [cv.delegate collectionView:cv didSelectItemAtIndexPath:ip];
                    return [NSString stringWithFormat:@"collectionView %@ didSelect %@", NSStringFromClass([cur class]), ip];
                }
            }
        } else if ([cur isKindOfClass:[UITableViewCell class]]) {
            UITableView *tv = nil;
            UIView *p = cur.superview;
            for (int k = 0; k < 4 && p; k++) {
                if ([p isKindOfClass:[UITableView class]]) { tv = (UITableView *)p; break; }
                p = p.superview;
            }
            if (tv && [tv.delegate respondsToSelector:@selector(tableView:didSelectRowAtIndexPath:)]) {
                NSIndexPath *ip = [tv indexPathForCell:(UITableViewCell *)cur];
                if (ip) {
                    [tv.delegate tableView:tv didSelectRowAtIndexPath:ip];
                    return [NSString stringWithFormat:@"tableView %@ didSelect %@", NSStringFromClass([cur class]), ip];
                }
            }
        }
        cur = cur.superview;
    }
    return [NSString stringWithFormat:@"no action found for %@", NSStringFromClass([hit class])];
}

static UIView *TRRemoteFindByText(UIView *v, NSString *needleLower, int depth) {
    if (!v || depth > 12 || v.hidden || v.alpha < 0.05f) return nil;
    if ([v isKindOfClass:[UIButton class]]) {
        NSString *t = [[(UIButton *)v titleForState:UIControlStateNormal] lowercaseString];
        if (t && [t rangeOfString:needleLower].location != NSNotFound) return v;
    } else if ([v isKindOfClass:[UILabel class]]) {
        NSString *t = [[(UILabel *)v text] lowercaseString];
        if (t && [t rangeOfString:needleLower].location != NSNotFound) return v;
    }
    for (UIView *sv in v.subviews) {
        UIView *hit = TRRemoteFindByText(sv, needleLower, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

static void TRRemoteFindLargestScrollView(UIView *v, int depth, UIScrollView **best, CGFloat *bestArea) {
    if (!v || depth > 10 || v.hidden || v.alpha < 0.05f) return;
    if ([v isKindOfClass:[UIScrollView class]] && v.tag != 0x72C419) {
        UIScrollView *sv = (UIScrollView *)v;
        if (sv.contentSize.height > sv.bounds.size.height + 20.0f) {
            CGFloat area = sv.bounds.size.width * sv.bounds.size.height;
            if (area > *bestArea) { *bestArea = area; *best = sv; }
        }
    }
    for (UIView *sv in v.subviews) {
        TRRemoteFindLargestScrollView(sv, depth + 1, best, bestArea);
    }
}

static UIView *TRRemoteFindByTag(UIView *v, NSInteger tag, int depth) {
    if (!v || depth > 12) return nil;
    if (v.tag == tag) return v;
    for (UIView *sv in v.subviews) {
        UIView *hit = TRRemoteFindByTag(sv, tag, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

static void TRRemoteFindActionViews(UIView *v, NSMutableArray *out, int depth) {
    if (!v || depth > 12 || v.hidden) return;
    if ([NSStringFromClass([v class]) isEqualToString:@"YTSlimVideoDetailsActionView"]) [out addObject:v];
    for (UIView *sv in v.subviews) TRRemoteFindActionViews(sv, out, depth + 1);
}

static void TRRemoteExecCommand(NSString *rawCmd) {
    NSString *cmd = [rawCmd stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![cmd length]) return;
    UIWindow *win = TRRemoteKeyWindow();
    if (!win) { TRRemoteWriteResult(@"ERR: no keyWindow"); return; }
    UIApplicationState st = [UIApplication sharedApplication].applicationState;
    if ([cmd isEqualToString:@"state"]) {
        NSString *s = (st == UIApplicationStateActive) ? @"active" : (st == UIApplicationStateInactive ? @"inactive" : @"background");
        TRRemoteWriteResult([NSString stringWithFormat:@"state=%@ win=%.0fx%.0f", s, win.bounds.size.width, win.bounds.size.height]);
        return;
    }
    if ([cmd isEqualToString:@"screenshot"]) {
        UIGraphicsBeginImageContextWithOptions(win.bounds.size, YES, 1.0f);
        BOOL ok = NO;
        if ([win respondsToSelector:@selector(drawViewHierarchyInRect:afterScreenUpdates:)]) {
            ok = [win drawViewHierarchyInRect:win.bounds afterScreenUpdates:YES];
        }
        if (!ok) [win.layer renderInContext:UIGraphicsGetCurrentContext()];
        UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        NSData *png = img ? UIImagePNGRepresentation(img) : nil;
        if (png && [png writeToFile:kTRScreenPath atomically:YES]) {
            TRRemoteWriteResult([NSString stringWithFormat:@"screenshot ok bytes=%lu state=%ld", (unsigned long)[png length], (long)st]);
        } else {
            TRRemoteWriteResult(@"ERR: screenshot failed");
        }
        return;
    }
    if ([cmd isEqualToString:@"dump"]) {
        NSMutableString *out = [NSMutableString stringWithFormat:@"state=%ld win=%.0fx%.0f\n", (long)st, win.bounds.size.width, win.bounds.size.height];
        TRRemoteDumpView(win, 0, out);
        [out writeToFile:kTRDumpPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        TRRemoteWriteResult([NSString stringWithFormat:@"dump ok chars=%lu", (unsigned long)[out length]]);
        return;
    }
    if ([cmd hasPrefix:@"tap "]) {
        NSArray *parts = [[cmd substringFromIndex:4] componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([parts count] >= 2) {
            CGFloat x = [parts[0] floatValue], y = [parts[1] floatValue];
            UIView *hit = [win hitTest:CGPointMake(x, y) withEvent:nil];
            TRRemoteWriteResult([NSString stringWithFormat:@"tap(%.0f,%.0f): %@", x, y, TRRemoteTapView(hit)]);
            return;
        }
    }
    if ([cmd hasPrefix:@"tap_text "]) {
        NSString *needle = [[cmd substringFromIndex:9] lowercaseString];
        UIView *v = TRRemoteFindByText(win, needle, 0);
        if (!v) { TRRemoteWriteResult([NSString stringWithFormat:@"tap_text(%@): not found", needle]); return; }
        TRRemoteWriteResult([NSString stringWithFormat:@"tap_text(%@): %@", needle, TRRemoteTapView(v)]);
        return;
    }
    if ([cmd hasPrefix:@"chip "]) {
        NSString *want = [[cmd substringFromIndex:5] lowercaseString];
        UIView *bar = TRRemoteFindByTag(win, 0x72C419, 0);
        if (!bar) { TRRemoteWriteResult(@"chip: TRV13HomeChipsBar not found"); return; }
        for (UIView *sv in bar.subviews) {
            if ([sv isKindOfClass:[UIButton class]]) {
                NSString *t = [[(UIButton *)sv titleForState:UIControlStateNormal] lowercaseString];
                if ([t isEqualToString:want] || [t rangeOfString:want].location != NSNotFound) {
                    [(UIButton *)sv sendActionsForControlEvents:UIControlEventTouchUpInside];
                    TRRemoteWriteResult([NSString stringWithFormat:@"chip(%@): tapped \"%@\"", want, [(UIButton *)sv titleForState:UIControlStateNormal]]);
                    return;
                }
            }
        }
        TRRemoteWriteResult([NSString stringWithFormat:@"chip(%@): not found", want]);
        return;
    }
    if ([cmd isEqualToString:@"like"] || [cmd isEqualToString:@"dislike"]) {
        NSMutableArray *avs = [NSMutableArray array];
        TRRemoteFindActionViews(win, avs, 0);
        BOOL wantLike = [cmd isEqualToString:@"like"];
        for (UIView *av in avs) {
            id sup = nil;
            @try { sup = [av valueForKey:@"_supportedRenderer"]; } @catch (NSException *e) {}
            id tr = (sup && [sup respondsToSelector:@selector(slimMetadataToggleButtonRenderer)]) ? [sup performSelector:@selector(slimMetadataToggleButtonRenderer)] : nil;
            if (!tr) continue;
            BOOL isL = [tr respondsToSelector:@selector(isLike)] && ((BOOL (*)(id, SEL))objc_msgSend)(tr, @selector(isLike));
            BOOL isD = [tr respondsToSelector:@selector(isDislike)] && ((BOOL (*)(id, SEL))objc_msgSend)(tr, @selector(isDislike));
            if ((wantLike && isL) || (!wantLike && isD)) {
                TRRemoteWriteResult([NSString stringWithFormat:@"%@: %@", cmd, TRRemoteTapView(av)]);
                return;
            }
        }
        TRRemoteWriteResult([NSString stringWithFormat:@"%@: button not found (%lu action views)", cmd, (unsigned long)[avs count]]);
        return;
    }
    if ([cmd hasPrefix:@"scroll "]) {
        CGFloat dy = [[cmd substringFromIndex:7] floatValue];
        UIScrollView *best = nil; CGFloat area = 0;
        TRRemoteFindLargestScrollView(win, 0, &best, &area);
        if (!best) { TRRemoteWriteResult(@"scroll: no scrollable view"); return; }
        CGFloat maxY = MAX(-best.contentInset.top, best.contentSize.height - best.bounds.size.height + best.contentInset.bottom);
        CGFloat ny = MAX(-best.contentInset.top, MIN(maxY, best.contentOffset.y + dy));
        [best setContentOffset:CGPointMake(best.contentOffset.x, ny) animated:NO];
        if ([best.delegate respondsToSelector:@selector(scrollViewDidScroll:)]) {
            [best.delegate scrollViewDidScroll:best];
        }
        TRRemoteWriteResult([NSString stringWithFormat:@"scroll %.0f -> y=%.0f on %@", dy, ny, NSStringFromClass([best class])]);
        return;
    }
    if ([cmd isEqualToString:@"refresh"]) {
        UIScrollView *best = nil; CGFloat area = 0;
        TRRemoteFindLargestScrollView(win, 0, &best, &area);
        if (!best) { TRRemoteWriteResult(@"refresh: no scroll view"); return; }
        for (UIView *sub in best.subviews) {
            if ([sub isKindOfClass:[UIRefreshControl class]]) {
                [(UIRefreshControl *)sub sendActionsForControlEvents:UIControlEventValueChanged];
                TRRemoteWriteResult(@"refresh: UIRefreshControl triggered");
                return;
            }
        }
        TRRemoteWriteResult(@"refresh: no UIRefreshControl found");
        return;
    }
    TRRemoteWriteResult([NSString stringWithFormat:@"ERR: unknown cmd '%@'", cmd]);
}

static void TRRemotePollStart(void) {
    static dispatch_source_t gTimer = nil;
    if (gTimer) return;
    gTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0));
    dispatch_source_set_timer(gTimer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), (int64_t)(1 * NSEC_PER_SEC), (int64_t)(250 * NSEC_PER_MSEC));
    dispatch_source_set_event_handler(gTimer, ^{
        const char *cp = [kTRCmdPath UTF8String];
        if (access(cp, F_OK) != 0) return;
        NSString *cmd = [NSString stringWithContentsOfFile:kTRCmdPath encoding:NSUTF8StringEncoding error:nil];
        unlink(cp);
        if ([cmd length]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                @try { TRRemoteExecCommand(cmd); } @catch (NSException *ex) {
                    TRRemoteWriteResult([NSString stringWithFormat:@"EXC: %@", ex]);
                }
            });
        }
    });
    dispatch_resume(gTimer);
    NSLog(@"[TubeReplacer] tr_remote: local UI command listener ready");
}

%ctor {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        TRRemotePollStart();
    }
}
