extern int majorVersion(void);
// v13fixes.x
// TubeReplacer
//
// 13.x: a search-results crash guard and the watch page layout (description above the buttons).
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "general.h"

// Searching crashed with "unrecognized selector -entry" sent to a cell that is not one of the app's entry cells (the
// section controller then calls -[cell entry] unconditionally). Skip those cells (they stay blank) and say which ones they are.
%hook YTSectionController
- (void)updateCell:(id)cell forEntry:(id)entry {
    if (cell && ![cell respondsToSelector:@selector(entry)]) {
        static int logged = 0;
        if (logged++ < 8) NSLog(@"[TubeReplacer] section %@: cell %@ has no -entry (entry %@), skipped", NSStringFromClass([self class]), NSStringFromClass([cell class]), NSStringFromClass([entry class]));
        return;
    }
    %orig;
}
%end

// 13.42.6 iPad: keep YTSlimVideoMetadataCell cleanly visible when reused across videos or recommendation taps.
%hook YTSlimVideoMetadataCell
- (void)prepareForReuse {
    %orig;
    ((UIView *)self).hidden = NO;
    ((UIView *)self).alpha = 1.0f;
}
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13) return;
    ((UIView *)self).hidden = NO;
    ((UIView *)self).alpha = 1.0f;
}
%end

// 13.42.6 iPad: prevent channel avatar and badge views from overlapping the subtitle/views line in YTGridVideoView
static UIView *TRV13IvarView(id obj, const char *name) {
    static NSMutableDictionary *gTRV13IvarCache = nil;
    if (!gTRV13IvarCache) gTRV13IvarCache = [[NSMutableDictionary alloc] init];
    Class cls = object_getClass(obj);
    NSString *key = [NSString stringWithFormat:@"%p:%s", cls, name];
    NSValue *val = gTRV13IvarCache[key];
    Ivar iv = NULL;
    if (val) {
        iv = (Ivar)[val pointerValue];
    } else {
        iv = class_getInstanceVariable(cls, name);
        gTRV13IvarCache[key] = [NSValue valueWithPointer:iv];
    }
    if (!iv) return nil;
    id v = object_getIvar(obj, iv);
    return [v isKindOfClass:[UIView class]] ? (UIView *)v : nil;
}
%hook YTGridVideoView
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        UIView *sub = TRV13IvarView(self, "_subtitleView");
        UIView *av = TRV13IvarView(self, "_channelThumbnailView");
        // Clear offscreen cornerRadius masks on multi-subview thumbnails (avoids 15-25 offscreen GPU passes/frame during iPad 3 swipe-down!)
        UIView *tv = TRV13IvarView(self, "_videoThumbnailView") ?: TRV13IvarView(self, "_thumbnailView");
        if (tv && tv.layer.cornerRadius != 0.0f) {
            tv.layer.cornerRadius = 0.0f;
            tv.layer.masksToBounds = NO;
        }
        // Keep crisp circular avatar only when it has zero subviews (single-layer clip, cheap on PowerVR SGX543MP4).
        if (av && av.frame.size.width > 12 && [av.subviews count] == 0) {
            CGFloat ar = av.frame.size.width / 2.0f;
            if (fabs(av.layer.cornerRadius - ar) > 0.5f) {
                av.layer.cornerRadius = ar;
                av.layer.masksToBounds = YES;
            }
        }
        if (!sub || sub.hidden || !sub.superview) return;
        UIView *host = sub.superview;
        CGRect sf = sub.frame;
        // On 13.42.6 fresh launch, YTVideoSubtitleView can have frame.size.height == 0 while its child YTLabels are 14pt tall!
        // Measure the true bottom from its visible subviews so avatar + channel name never overlap "1.2M views · 4 months ago".
        CGFloat childMaxY = 0.0f;
        for (UIView *c in sub.subviews) {
            if (!c.hidden && c.frame.size.height > 0.5f) {
                childMaxY = MAX(childMaxY, CGRectGetMaxY(c.frame));
            }
        }
        if (sf.size.height < childMaxY) {
            sf.size.height = childMaxY;
            sub.frame = sf;
        }
        if (sf.size.height < 1.0f) return;
        CGFloat subBottom = CGRectGetMaxY(sf);
        CGFloat maxHostH = host.bounds.size.height;
        BOOL hasAV = (av && !av.hidden && av.superview == host && av.frame.size.width > 1 && av.frame.size.height > 1);
        CGRect af = hasAV ? av.frame : CGRectZero;
        if (hasAV && CGRectGetMinY(af) < subBottom + 6.0f) {
            CGFloat newY = subBottom + 8.0f;
            if (maxHostH > 0 && newY + af.size.height > maxHostH - 4.0f) {
                newY = MAX(subBottom + 4.0f, maxHostH - af.size.height - 4.0f);
            }
            if (fabs(newY - af.origin.y) > 0.5f) {
                af.origin.y = newY;
                av.frame = af;
            }
        }
        // Keep sibling channel-name YTLabel vertically centered with avatar and strictly below _subtitleView.
        CGFloat minChanY = subBottom + 4.0f;
        CGFloat chanMinX = hasAV ? (CGRectGetMaxX(af) + 8.0f) : sf.origin.x;
        for (UIView *sv in host.subviews) {
            if (sv == sub || sv == av || sv.hidden || sv.frame.size.height < 1) continue;
            if (![sv isKindOfClass:[UILabel class]]) continue;
            CGRect lf = sv.frame;
            if (CGRectGetMaxY(lf) <= sf.origin.y + 2.0f) continue; // skip title above subtitle
            BOOL isBesideAV = hasAV && lf.origin.x >= af.origin.x && lf.origin.x <= CGRectGetMaxX(af) + 28.0f;
            BOOL overlapsSub = CGRectIntersectsRect(lf, sf);
            if (!isBesideAV && !overlapsSub) continue;
            if (hasAV) {
                CGFloat targetY = MAX(minChanY, CGRectGetMidY(af) - lf.size.height / 2.0f);
                if (maxHostH > 0 && targetY + lf.size.height > maxHostH - 2.0f) {
                    targetY = MAX(minChanY, maxHostH - lf.size.height - 2.0f);
                }
                if (fabs(lf.origin.y - targetY) > 0.5f || lf.origin.x < chanMinX) {
                    lf.origin.y = targetY;
                    if (lf.origin.x < chanMinX) {
                        CGFloat dx = chanMinX - lf.origin.x;
                        lf.origin.x = chanMinX;
                        if (lf.size.width > dx + 20.0f) lf.size.width -= dx;
                    }
                    sv.frame = lf;
                }
            } else if (overlapsSub) {
                lf.origin.y = minChanY;
                sv.frame = lf;
            }
        }
        const char *badgeNames[] = { "_badgesView", "_bottomBadgesView", "_standaloneBadgeView", NULL };
        for (int bi = 0; badgeNames[bi]; bi++) {
            UIView *bv = TRV13IvarView(self, badgeNames[bi]);
            if (!bv || bv.hidden || bv.superview != host || bv.frame.size.height < 1) continue;
            CGRect bf = bv.frame;
            BOOL moved = NO;
            if (CGRectIntersectsRect(bf, sf)) { bf.origin.y = subBottom + 2.0f; moved = YES; }
            if (hasAV && CGRectIntersectsRect(bf, af)) { bf.origin.y = CGRectGetMaxY(af) + 2.0f; moved = YES; }
            if (moved) bv.frame = bf;
        }
    } @catch (NSException *e) {}
}
%end

// ---- iPad landscape watch page of 11.x / 12.x ----

static BOOL TRPadV1112(void) {
    int mv = majorVersion();
    return (mv == 11 || mv == 12) && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad;
}
static BOOL TRSend0(id o, SEL s) { return [o respondsToSelector:s] ? ((BOOL (*)(id, SEL))objc_msgSend)(o, s) : NO; }

// The wide layout shows the video info (and sections the app counts as "details") in the left column and the rest in
// the right one. Comments were in the list on the right: count the comment sections as details, so they sit below the video info.
%hook YTWatchNextResultsViewController
- (BOOL)containsMetadataRenderer:(id)section {
    BOOL r = %orig;
    if (r || !TRPadV1112()) return r;
    @try {
        if (![NSStringFromClass([section class]) isEqualToString:@"YTIItemSectionRenderer"]) return r;
        NSArray *items = [section respondsToSelector:@selector(contentsArray)] ? [section performSelector:@selector(contentsArray)] : nil;
        for (id it in items) {
            if (TRSend0(it, @selector(hasCommentThreadRenderer)) || TRSend0(it, @selector(hasCommentsHeaderRenderer))) return YES;
        }
    } @catch (NSException *e) {}
    return r;
}
%end

// The right column is narrow, but the regular size class picks the wide row layout (with the channel picture): the text ran
// off the edge. Use the compact row layout whenever the row is narrow.
%hook YTCompactVideoView
- (void)layoutSubviews {
    if (TRPadV1112() && [self respondsToSelector:@selector(layoutSubviews_compact)]) {
        CGFloat w = ((UIView *)self).bounds.size.width;
        if (w > 0 && w < 520) { ((void (*)(id, SEL))objc_msgSend)(self, @selector(layoutSubviews_compact)); return; }
    }
    %orig;
    if (majorVersion() == 13) @try {
        UIView *tv = TRV13IvarView(self, "_videoThumbnailView") ?: TRV13IvarView(self, "_thumbnailView");
        if (tv && tv.layer.cornerRadius != 0.0f) {
            tv.layer.cornerRadius = 0.0f;
            tv.layer.masksToBounds = NO;
        }
    } @catch (NSException *e) {}
}
%end

// Lightweight modern YouTube pill-shaped Subscribe button on 13.x
%hook YTSubscribeSwitch
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13) return;
    @try {
        UIView *me = (UIView *)self;
        CGFloat h = me.bounds.size.height;
        if (h >= 20.0f && h <= 52.0f) {
            CGFloat r = floor(h / 2.0f);
            if (fabs(me.layer.cornerRadius - r) > 0.5f) {
                me.layer.cornerRadius = r;
                me.layer.masksToBounds = YES;
            }
        }
    } @catch (NSException *e) {}
}
%end

// v12's player overlay has its own Share and Add to buttons, which the watch page's action row already offers
%hook YTContentVideoPlayerOverlayView
- (void)setAddToButtonVisible:(BOOL)v { %orig(majorVersion() == 12 ? NO : v); }
- (void)setShareButtonVisible:(BOOL)v { %orig(majorVersion() == 12 ? NO : v); }
- (void)setAddToButtonHidden:(BOOL)h animated:(BOOL)a { %orig(majorVersion() == 12 ? YES : h, a); }
- (void)setShareButtonHidden:(BOOL)h animated:(BOOL)a { %orig(majorVersion() == 12 ? YES : h, a); }
%end

// YouTube Studio 1.3.0 asks Google for its minimum version and shows a blocking "out of date" screen when this old build is refused
%hook KATUpdateChecker
- (void)checkForUpdates { NSLog(@"[TubeReplacer] studio: update check skipped"); }
- (void)processResult { }
- (void)showUpdateRequiredViewController { NSLog(@"[TubeReplacer] studio: update-required screen suppressed"); }
- (void)showUpdateRecommendedAlert { }
%end

// the first panel switch after sign-in is made with no navigation endpoint, builds no view controller from it and hands nil to
// displayViewController:, which puts it into an array and aborts. Use the dashboard endpoint then, and never display nil.
%hook KATDualPanelViewController
- (void)displayViewController:(id)vc {
    if (!vc) { NSLog(@"[TubeReplacer] studio: displayViewController nil ignored"); return; }
    %orig;
}
- (void)navigateToNextNavEndpoint:(id)ep {
    if (!ep) {
        id left = [self respondsToSelector:@selector(leftViewController)] ? [self performSelector:@selector(leftViewController)] : nil;
        SEL dash = NSSelectorFromString(@"navEndpointForDashboard");
        if (left && [left respondsToSelector:dash]) ep = [left performSelector:dash];
        if (!ep) { // 1.6+ has no such method on the panel: build the dashboard browse endpoint
            @try {
                Class be = NSClassFromString(@"YTIBrowseEndpoint"), ne = NSClassFromString(@"KATNavigationEndpoint");
                id b = [[[be alloc] init] autorelease]; [b performSelector:@selector(setBrowseId:) withObject:@"FEdashboard"];
                ep = [[[ne alloc] performSelector:NSSelectorFromString(@"initWithBrowseEndpoint:") withObject:b] autorelease];
            } @catch (NSException *e) { NSLog(@"[TubeReplacer] studio: dashboard endpoint failed %@", e); }
        }
        NSLog(@"[TubeReplacer] studio: navigateToNextNavEndpoint nil -> %@", ep);
        if (!ep) return;
    }
    %orig(ep);
}
%end
// the same on the single panel layout (iPhone) of Studio 1.6+ / 17.x
%hook KATSinglePanelViewController
- (void)displayViewController:(id)vc {
    if (!vc) { NSLog(@"[TubeReplacer] studio: displayViewController nil ignored"); return; }
    %orig;
}
- (void)navigateToNextNavEndpoint:(id)ep {
    if (!ep) {
        id left = [self respondsToSelector:@selector(leftViewController)] ? [self performSelector:@selector(leftViewController)] : nil;
        SEL dash = NSSelectorFromString(@"navEndpointForDashboard");
        if (left && [left respondsToSelector:dash]) ep = [left performSelector:dash];
        if (!ep) { // 1.6+ has no such method on the panel: build the dashboard browse endpoint
            @try {
                Class be = NSClassFromString(@"YTIBrowseEndpoint"), ne = NSClassFromString(@"KATNavigationEndpoint");
                id b = [[[be alloc] init] autorelease]; [b performSelector:@selector(setBrowseId:) withObject:@"FEdashboard"];
                ep = [[[ne alloc] performSelector:NSSelectorFromString(@"initWithBrowseEndpoint:") withObject:b] autorelease];
            } @catch (NSException *e) { NSLog(@"[TubeReplacer] studio: dashboard endpoint failed %@", e); }
        }
        NSLog(@"[TubeReplacer] studio: navigateToNextNavEndpoint nil -> %@", ep);
        if (!ep) return;
    }
    %orig(ep);
}
%end
