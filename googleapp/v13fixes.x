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
static char kTRV13CardKey;
static void TRV13SetLabelStyle(UILabel *lbl, UIFont *font, UIColor *color) {
    if (!lbl) return;
    if (lbl.attributedText && [lbl.attributedText length] > 0) {
        NSMutableAttributedString *ma = [[lbl.attributedText mutableCopy] autorelease];
        NSRange full = NSMakeRange(0, [ma length]);
        if (font) [ma addAttribute:NSFontAttributeName value:font range:full];
        if (color) [ma addAttribute:NSForegroundColorAttributeName value:color range:full];
        lbl.attributedText = ma;
    } else {
        if (font) lbl.font = font;
        if (color) lbl.textColor = color;
    }
}
static BOOL TRV13IsDarkModePad(void) {
    @try {
        Class psc = NSClassFromString(@"YTPageStyleController");
        if ([psc respondsToSelector:@selector(pageStyle)]) {
            return ((long (*)(id, SEL))objc_msgSend)(psc, @selector(pageStyle)) == 1;
        }
    } @catch (NSException *e) {}
    return NO;
}
static UIImageView *TRV13FindLargestLeafImage(UIView *root, int depth) {
    if (!root || depth > 3) return nil;
    UIImageView *best = nil;
    CGFloat bestArea = 0;
    for (UIView *sv in root.subviews) {
        if ([sv isKindOfClass:[UIImageView class]] && [sv.subviews count] == 0) {
            CGFloat area = sv.bounds.size.width * sv.bounds.size.height;
            if (area > bestArea) { bestArea = area; best = (UIImageView *)sv; }
        } else {
            UIImageView *subBest = TRV13FindLargestLeafImage(sv, depth + 1);
            if (subBest) {
                CGFloat area = subBest.bounds.size.width * subBest.bounds.size.height;
                if (area > bestArea) { bestArea = area; best = subBest; }
            }
        }
    }
    return best;
}
static BOOL TRV13IsGreySurfacePad(UIColor *c) {
    if (!c) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([c getRed:&r green:&g blue:&b alpha:&a]) {
        return a > 0.85f && r > 0.08f && r < 0.25f && fabs(r - g) < 0.03f && fabs(g - b) < 0.03f;
    }
    CGFloat w = 0;
    if ([c getWhite:&w alpha:&a]) {
        return a > 0.85f && w > 0.08f && w < 0.25f;
    }
    return NO;
}
static void TRV13EnforceCardSurfaceAndCorners(UIView *cardView, UIView *host, UIView *tv, BOOL wideCard, BOOL dark) {
    UIColor *surface = dark ? [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f] : [UIColor whiteColor];
    if (wideCard) {
        if (![cardView.backgroundColor isEqual:surface]) cardView.backgroundColor = surface;
        if (host) {
            if (![host.backgroundColor isEqual:surface]) host.backgroundColor = surface;
            if (host.superview && host.superview != cardView && ![host.superview.backgroundColor isEqual:surface]) {
                host.superview.backgroundColor = surface;
            }
        }
        UIView *p = cardView.superview;
        for (int pi = 0; pi < 3 && p; pi++) {
            if (![p.backgroundColor isEqual:surface]) p.backgroundColor = surface;
            if ([p isKindOfClass:[UICollectionViewCell class]]) break;
            p = p.superview;
        }
        // Clear any stray #212121 overlay background on direct subviews of host/slide view (keep thumbnails/badges/buttons untouched)
        if (host) {
            for (UIView *sv in host.subviews) {
                if (sv.bounds.size.width >= 500.0f && sv.bounds.size.height >= 120.0f && ![sv isKindOfClass:[UILabel class]]) {
                    if (![sv.backgroundColor isEqual:surface] && ![sv.backgroundColor isEqual:[UIColor clearColor]]) {
                        sv.backgroundColor = surface;
                    }
                }
            }
        }
    }
    if (tv && tv.bounds.size.width >= 160.0f) {
        if (tv.layer.cornerRadius != 0.0f) {
            tv.layer.cornerRadius = 0.0f;
            tv.layer.masksToBounds = NO;
        }
        // Round the direct YTImageView child (clips the 293x166 image cleanly to 12pt WITHOUT clipping sibling YTBadge!)
        for (UIView *c in tv.subviews) {
            if (c.bounds.size.width >= 160.0f && c.bounds.size.height >= 90.0f && [c isKindOfClass:NSClassFromString(@"YTImageView")]) {
                if (fabs(c.layer.cornerRadius - 12.0f) > 0.5f || !c.clipsToBounds) {
                    c.layer.cornerRadius = 12.0f;
                    c.layer.masksToBounds = YES;
                    c.clipsToBounds = YES;
                }
            }
        }
    }
}
%hook YTSlideForActionsView
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        if (TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
            c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
        }
    }
    %orig(c);
}
%end
%hook YTGridVideoCell
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        if (TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
            c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
        }
    }
    %orig(c);
}
- (void)prepareForReuse {
    %orig;
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad()) {
        UIColor *deep = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
        ((UIView *)self).backgroundColor = deep;
    }
}
%end
%hook YTGridVideoView
- (void)prepareForReuse {
    %orig;
    objc_setAssociatedObject(self, &kTRV13CardKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
}
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        if (TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
- (void)pageStyleDidChange:(long long)pageStyle {
    %orig;
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        objc_setAssociatedObject(self, &kTRV13CardKey, nil, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [(UIView *)self setNeedsLayout];
    }
}
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        UIView *sub = TRV13IvarView(self, "_subtitleView");
        if (!sub || sub.hidden || !sub.superview) return;
        UIView *host = sub.superview;
        CGFloat hostW = host.bounds.size.width;
        CGFloat hostH = host.bounds.size.height;
        BOOL wideCard = (hostW >= 500.0f && hostH >= 130.0f);
        BOOL dark = TRV13IsDarkModePad();
        UIView *tv = TRV13IvarView(self, "_videoThumbnailView") ?: TRV13IvarView(self, "_thumbnailView");
        if (!tv) {
            for (UIView *sv in host.subviews) {
                if (sv.bounds.size.width >= 160.0f && sv.bounds.size.height >= 90.0f) { tv = sv; break; }
            }
        }
        // ALWAYS enforce #0F0F0F/#FFFFFF surface and crisp 12pt rounded thumbnail corners (cheap CALayer float reads —
        // immune to YouTube resetting backgroundColor or replacing image views on pull-to-refresh!).
        TRV13EnforceCardSurfaceAndCorners((UIView *)self, host, tv, wideCard, dark);
        static BOOL sLoggedSurface = NO;
        if (!sLoggedSurface && wideCard) {
            sLoggedSurface = YES;
            NSLog(@"[TubeReplacer] v13 card surface diag: dark=%d self=%@ host=%@ hostSup=%@(%@) cellSup=%@(%@)",
                dark, ((UIView *)self).backgroundColor, host.backgroundColor,
                host.superview ? NSStringFromClass([host.superview class]) : @"-", host.superview.backgroundColor,
                ((UIView *)self).superview ? NSStringFromClass([((UIView *)self).superview class]) : @"-", ((UIView *)self).superview.backgroundColor);
        }

        // Fast-path cache: skip ALL recursive walks, boundingRect, sizeToFit, and NSStringFromClass work
        // when this cell was already laid out for the same text, size, and theme.
        NSString *firstTitleText = nil;
        UILabel *firstTitleLbl = nil;
        for (UIView *sv in host.subviews) {
            if (sv != sub && [sv isKindOfClass:[UILabel class]] && CGRectGetMaxY(sv.frame) <= sub.frame.origin.y + 4.0f) {
                firstTitleLbl = (UILabel *)sv;
                firstTitleText = firstTitleLbl.text;
                break;
            }
        }
        BOOL fontReset = NO;
        if (wideCard && firstTitleLbl && firstTitleLbl.attributedText && [firstTitleLbl.attributedText length] > 0) {
            UIFont *curF = [firstTitleLbl.attributedText attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
            if (curF && curF.pointSize < 15.0f) fontReset = YES;
        }
        NSString *ck = [NSString stringWithFormat:@"%.0fx%.0f:%d:%lu:%@",
            hostW, hostH, dark ? 1 : 0, (unsigned long)[firstTitleText hash], firstTitleText ?: @""];
        NSString *prevCK = objc_getAssociatedObject(self, &kTRV13CardKey);
        if (!fontReset && prevCK && [prevCK isEqualToString:ck] && sub.frame.size.height >= 1.0f) {
            return;
        }
        objc_setAssociatedObject(self, &kTRV13CardKey, ck, OBJC_ASSOCIATION_COPY_NONATOMIC);

        UIView *av = TRV13IvarView(self, "_channelThumbnailView");
        if (tv && tv.bounds.size.width >= 160.0f) {
            for (UIView *bv in tv.subviews) {
                if (![NSStringFromClass([bv class]) isEqualToString:@"YTBadge"]) continue;
                BOOL isLive = NO;
                UILabel *bl = nil;
                for (UIView *c in bv.subviews) {
                    if ([c isKindOfClass:[UILabel class]]) {
                        bl = (UILabel *)c;
                        NSString *bt = [bl.text uppercaseString] ?: @"";
                        if ([bt rangeOfString:@"LIVE"].location != NSNotFound) isLive = YES;
                    }
                }
                if (!isLive && bl) {
                    UIFont *badgeFont = [UIFont systemFontOfSize:11.5f weight:UIFontWeightSemibold];
                    TRV13SetLabelStyle(bl, badgeFont, [UIColor whiteColor]);
                    bl.textAlignment = NSTextAlignmentCenter;
                    NSString *bt = bl.text ?: @"";
                    CGSize bsz = [bt sizeWithAttributes:@{ NSFontAttributeName: badgeFont }];
                    CGFloat bw = MAX(32.0f, ceil(bsz.width) + 12.0f);
                    CGFloat bh = MAX(18.0f, ceil(bsz.height) + 4.0f);
                    bv.layer.cornerRadius = 6.0f;
                    bv.layer.masksToBounds = YES;
                    bv.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.84f];
                    if (tv.bounds.size.width > bw + 14.0f && tv.bounds.size.height > bh + 14.0f) {
                        bv.frame = CGRectMake(tv.bounds.size.width - bw - 8.0f, tv.bounds.size.height - bh - 8.0f, bw, bh);
                    }
                    for (UIView *c in bv.subviews) {
                        if ([c isKindOfClass:[UIImageView class]]) c.frame = bv.bounds;
                    }
                    bl.frame = bv.bounds;
                }
            }
        }

        UIColor *surface = dark ? [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f] : [UIColor whiteColor];
        if (wideCard) {
            ((UIView *)self).backgroundColor = surface;
            host.backgroundColor = surface;
            UIView *p = ((UIView *)self).superview;
            for (int pi = 0; pi < 3 && p; pi++) {
                p.backgroundColor = surface;
                if ([p isKindOfClass:[UICollectionViewCell class]]) break;
                p = p.superview;
            }
        }
        if (!av || av.superview != host) {
            for (UIView *sv in host.subviews) {
                if ([NSStringFromClass([sv class]) isEqualToString:@"YTImageView"] && sv.frame.size.width >= 24.0f && sv.frame.size.width <= 44.0f && sv.frame.origin.x > 250.0f) {
                    av = sv;
                    break;
                }
            }
        }

        BOOL hasAV = (av && !av.hidden && av.superview == host && av.frame.size.width > 1 && av.frame.size.height > 1);
        if (hasAV && wideCard) {
            CGRect af0 = av.frame;
            if (fabs(af0.size.width - 36.0f) > 0.5f || fabs(af0.size.height - 36.0f) > 0.5f) {
                af0.size.width = 36.0f;
                af0.size.height = 36.0f;
                av.frame = af0;
            }
        }
        if (hasAV) {
            CGFloat ar = av.frame.size.width / 2.0f;
            if ([av.subviews count] == 0) {
                if (fabs(av.layer.cornerRadius - ar) > 0.5f) {
                    av.layer.cornerRadius = ar;
                    av.layer.masksToBounds = YES;
                }
            } else {
                UIImageView *avLeaf = TRV13FindLargestLeafImage(av, 0);
                if (avLeaf && fabs(avLeaf.layer.cornerRadius - ar) > 0.5f) {
                    avLeaf.layer.cornerRadius = ar;
                    avLeaf.layer.masksToBounds = YES;
                }
            }
        }

        CGRect sf = sub.frame;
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

        CGFloat origSubY = sf.origin.y;
        CGFloat titleX = sf.origin.x;
        CGFloat titleW = MAX(180.0f, hostW - titleX - 56.0f);

        UILabel *titleLbl = nil;
        UILabel *chanLbl = nil;
        for (UIView *sv in host.subviews) {
            if (sv == sub || sv == av || sv.hidden) continue;
            if (wideCard && [NSStringFromClass([sv class]) isEqualToString:@"YTQTMButton"] && sv.frame.origin.x > hostW - 100.0f) {
                sv.frame = CGRectMake(hostW - 46.0f, 8.0f, 40.0f, 40.0f);
                continue;
            }
            if (![sv isKindOfClass:[UILabel class]] || sv.frame.size.height < 1.0f) continue;
            if (CGRectGetMaxY(sv.frame) <= origSubY + 2.0f) {
                if (!titleLbl || sv.frame.origin.y < titleLbl.frame.origin.y) titleLbl = (UILabel *)sv;
            } else {
                if (!chanLbl) chanLbl = (UILabel *)sv;
            }
        }

        CGFloat subBottom = CGRectGetMaxY(sf);
        if (wideCard && titleLbl) {
            UIFont *tf = [UIFont systemFontOfSize:16.0f weight:UIFontWeightSemibold];
            titleLbl.numberOfLines = 2;
            titleLbl.lineBreakMode = NSLineBreakByTruncatingTail;
            TRV13SetLabelStyle(titleLbl, tf, dark ? [UIColor colorWithWhite:0.95f alpha:1.0f] : [UIColor colorWithWhite:0.06f alpha:1.0f]);
            NSString *tt = titleLbl.text ?: @"";
            CGRect tbox = [tt boundingRectWithSize:CGSizeMake(titleW, 120.0f)
                                           options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading
                                        attributes:@{ NSFontAttributeName: tf }
                                           context:nil];
            CGFloat th = MAX(22.0f, MIN(44.0f, ceil(tbox.size.height)));
            titleLbl.frame = CGRectMake(titleX, 14.0f, titleW, th);

            // Reflow subtitle children cleanly at 13pt muted grey, 6pt below title
            NSMutableArray *subLbls = [NSMutableArray array];
            for (UIView *c in sub.subviews) {
                if ([c isKindOfClass:[UILabel class]] && !c.hidden) [subLbls addObject:c];
            }
            [subLbls sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
                return a.frame.origin.x < b.frame.origin.x ? NSOrderedAscending : (a.frame.origin.x > b.frame.origin.x ? NSOrderedDescending : NSOrderedSame);
            }];
            CGFloat sx = 0.0f;
            CGFloat sh = 18.0f;
            UIFont *subFont = [UIFont systemFontOfSize:13.0f];
            UIColor *subCol = dark ? [UIColor colorWithWhite:0.67f alpha:1.0f] : [UIColor colorWithWhite:0.38f alpha:1.0f];
            for (UILabel *sl in subLbls) {
                TRV13SetLabelStyle(sl, subFont, subCol);
                NSString *st = sl.text ?: @"";
                CGFloat sw = ceil([st sizeWithAttributes:@{ NSFontAttributeName: subFont }].width);
                sl.frame = CGRectMake(sx, 0.0f, sw, sh);
                sx += sw;
            }
            sf = CGRectMake(titleX, CGRectGetMaxY(titleLbl.frame) + 6.0f, MAX(120.0f, MIN(titleW, sx + 8.0f)), sh);
            sub.frame = sf;
            subBottom = CGRectGetMaxY(sf);
        }

        CGRect af = hasAV ? av.frame : CGRectZero;
        if (hasAV) {
            CGFloat targetAvY = wideCard ? (subBottom + 12.0f) : MAX(CGRectGetMinY(af), subBottom + 8.0f);
            if (hostH > 0 && targetAvY + af.size.height > hostH - 6.0f) {
                targetAvY = MAX(subBottom + 4.0f, hostH - af.size.height - 6.0f);
            }
            if (fabs(targetAvY - af.origin.y) > 0.5f) {
                af.origin.y = targetAvY;
                av.frame = af;
            }
        }
        CGFloat minChanY = subBottom + 4.0f;
        CGFloat chanMinX = hasAV ? (CGRectGetMaxX(af) + (wideCard ? 10.0f : 8.0f)) : titleX;
        if (chanLbl) {
            if (wideCard) {
                chanLbl.lineBreakMode = NSLineBreakByTruncatingTail;
                TRV13SetLabelStyle(chanLbl, [UIFont systemFontOfSize:13.5f weight:UIFontWeightMedium], dark ? [UIColor colorWithWhite:0.78f alpha:1.0f] : [UIColor colorWithWhite:0.32f alpha:1.0f]);
            }
            CGRect lf = chanLbl.frame;
            CGFloat lh = wideCard ? 20.0f : lf.size.height;
            CGFloat targetY = hasAV ? MAX(minChanY, CGRectGetMidY(af) - lh / 2.0f) : minChanY;
            if (hostH > 0 && targetY + lh > hostH - 4.0f) targetY = MAX(minChanY, hostH - lh - 4.0f);
            lf.origin.x = chanMinX;
            lf.origin.y = targetY;
            lf.size.width = MAX(80.0f, hostW - chanMinX - 24.0f);
            lf.size.height = lh;
            chanLbl.frame = lf;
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
        if (wideCard) {
            UIView *div = [host viewWithTag:0x7B01];
            if (!div) {
                div = [[[UIView alloc] initWithFrame:CGRectMake(16.0f, hostH - 0.5f, hostW - 32.0f, 0.5f)] autorelease];
                div.tag = 0x7B01;
                div.userInteractionEnabled = NO;
                [host addSubview:div];
            }
            div.frame = CGRectMake(16.0f, hostH - 0.5f, hostW - 32.0f, 0.5f);
            div.backgroundColor = dark ? [UIColor colorWithWhite:1.0f alpha:0.07f] : [UIColor colorWithWhite:0.0f alpha:0.06f];
        }
    } @catch (NSException *e) {}
}
%end

// 13.42.6 iPad: round the minimized floating corner player (256x144) like modern PiP and hide the square border image behind it.
static void TRV13StyleMiniPlayer(UIView *watchView) {
    if (!watchView) return;
    UIView *pv = nil;
    UIImageView *bgBorder = nil;
    for (UIView *sv in watchView.subviews) {
        if ([sv isKindOfClass:NSClassFromString(@"YTPlayerView")]) pv = sv;
        else if ([sv isKindOfClass:[UIImageView class]] && sv.bounds.size.width >= 200.0f && sv.bounds.size.width <= 380.0f && sv.bounds.size.height >= 110.0f && sv.bounds.size.height <= 240.0f) {
            bgBorder = (UIImageView *)sv;
        }
    }
    if (!pv) return;
    BOOL mini = (pv.bounds.size.width > 10.0f && pv.bounds.size.width <= 360.0f);
    if (mini) {
        BOOL dark = TRV13IsDarkModePad();
        if (fabs(pv.layer.cornerRadius - 12.0f) > 0.5f) {
            pv.layer.cornerRadius = 12.0f;
            pv.layer.masksToBounds = YES;
            pv.clipsToBounds = YES;
        }
        pv.layer.borderWidth = 1.0f;
        pv.layer.borderColor = (dark ? [UIColor colorWithWhite:1.0f alpha:0.20f] : [UIColor colorWithWhite:0.0f alpha:0.12f]).CGColor;
        if (bgBorder && !bgBorder.hidden) bgBorder.hidden = YES;
    } else {
        if (pv.layer.cornerRadius != 0.0f) {
            pv.layer.cornerRadius = 0.0f;
            pv.layer.borderWidth = 0.0f;
        }
        if (bgBorder && bgBorder.hidden) bgBorder.hidden = NO;
    }
}
%hook YTWatchView
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        if (TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try { TRV13StyleMiniPlayer((UIView *)self); } @catch (NSException *e) {}
}
%end

// Unified rich #0F0F0F dark mode & clean polish across the 13.42.6 iPad watch page (metadata, owner, recommendations, comments, replies panel).
static void TRV13ApplyWatchSurface(UIView *v) {
    if (!v || majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    BOOL dark = TRV13IsDarkModePad();
    UIColor *surface = dark ? [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f] : [UIColor whiteColor];
    if (![v.backgroundColor isEqual:surface]) v.backgroundColor = surface;
}
%hook YTSlimVideoMetadataCell
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
        c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
%end
%hook YTWatchNextView
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
        c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
- (void)layoutSubviews { %orig; @try { TRV13ApplyWatchSurface((UIView *)self); } @catch (NSException *e) {} }
%end
%hook YTAutonavHeaderView
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
        c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
- (void)layoutSubviews {
    %orig;
    @try {
        TRV13ApplyWatchSurface((UIView *)self);
        if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
            UIView *me = (UIView *)self;
            if (me.superview && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(me.superview.backgroundColor)) {
                me.superview.backgroundColor = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
            }
        }
    } @catch (NSException *e) {}
}
%end
%hook YTEngagementPanelHeaderView
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
        c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        UIView *me = (UIView *)self;
        BOOL dark = TRV13IsDarkModePad();
        TRV13ApplyWatchSurface(me);
        UIView *sep = [me viewWithTag:0x7B21];
        if (!sep) {
            sep = [[[UIView alloc] initWithFrame:CGRectMake(0, me.bounds.size.height - 0.5f, me.bounds.size.width, 0.5f)] autorelease];
            sep.tag = 0x7B21;
            sep.userInteractionEnabled = NO;
            [me addSubview:sep];
        }
        sep.frame = CGRectMake(0, me.bounds.size.height - 0.5f, me.bounds.size.width, 0.5f);
        sep.backgroundColor = dark ? [UIColor colorWithWhite:1.0f alpha:0.10f] : [UIColor colorWithWhite:0.0f alpha:0.08f];
    } @catch (NSException *e) {}
}
%end
%hook YTCommentThreadCell
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
        c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        TRV13ApplyWatchSurface((UIView *)self);
        BOOL dark = TRV13IsDarkModePad();
        UIColor *surface = dark ? [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f] : [UIColor whiteColor];
        for (UIView *sv in ((UIView *)self).subviews) {
            if ([sv isKindOfClass:[UIImageView class]] && sv.bounds.size.height > 40.0f) {
                sv.hidden = YES; // hide old 13.x grey card background image behind comments
            } else if (![sv isKindOfClass:[UILabel class]] && sv.bounds.size.height > 40.0f) {
                if (![sv.backgroundColor isEqual:surface] && ![sv.backgroundColor isEqual:[UIColor clearColor]]) sv.backgroundColor = surface;
            }
        }
        UIView *div = [((UIView *)self) viewWithTag:0x7B22];
        if (!div) {
            div = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
            div.tag = 0x7B22;
            div.userInteractionEnabled = NO;
            [((UIView *)self) addSubview:div];
        }
        div.frame = CGRectMake(72.0f, ((UIView *)self).bounds.size.height - 0.5f, MAX(40.0f, ((UIView *)self).bounds.size.width - 88.0f), 0.5f);
        div.backgroundColor = dark ? [UIColor colorWithWhite:1.0f alpha:0.07f] : [UIColor colorWithWhite:0.0f alpha:0.06f];
    } @catch (NSException *e) {}
}
%end
%hook YTCommentView
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
        c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
%end
%hook YTCollectionSeparatorView
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        UIView *me = (UIView *)self;
        BOOL dark = TRV13IsDarkModePad();
        me.backgroundColor = dark ? [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f] : [UIColor whiteColor];
        UIView *line = [me viewWithTag:0x7B23];
        if (!line) {
            line = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
            line.tag = 0x7B23;
            line.userInteractionEnabled = NO;
            [me addSubview:line];
        }
        line.frame = CGRectMake(16.0f, floor(me.bounds.size.height / 2.0f), MAX(40.0f, me.bounds.size.width - 32.0f), 0.5f);
        line.backgroundColor = dark ? [UIColor colorWithWhite:1.0f alpha:0.10f] : [UIColor colorWithWhite:0.0f alpha:0.08f];
    } @catch (NSException *e) {}
}
%end
// Fix 13.42.6 YTCommentsHeaderView height (71pt vs composer avatar ending at 88pt -> overlapped first comment's pfp!)
// and style the "Add a public comment..." composer box as a crisp modern rounded pill.
%hook YTCommentsHeaderView
+ (CGSize)cellSizeForEntry:(id)entry size:(CGSize)size {
    CGSize r = %orig;
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        if (r.height < 94.0f) r.height = 94.0f;
    }
    return r;
}
- (CGSize)sizeThatFits:(CGSize)size {
    CGSize r = %orig;
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        if (r.height < 94.0f) r.height = 94.0f;
    }
    return r;
}
- (void)setBackgroundColor:(UIColor *)c {
    if (majorVersion() == 13 && [[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad && TRV13IsDarkModePad() && TRV13IsGreySurfacePad(c)) {
        c = [UIColor colorWithRed:0.059f green:0.059f blue:0.059f alpha:1.0f];
    }
    %orig(c);
}
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        UIView *me = (UIView *)self;
        BOOL dark = TRV13IsDarkModePad();
        TRV13ApplyWatchSurface(me);
        CGFloat H = me.bounds.size.height;
        CGFloat W = me.bounds.size.width;
        // Find the inner container holding YTImageView (composer avatar), YTButton (input box), and input label.
        UIView *box = me;
        for (UIView *sv in me.subviews) {
            if ([sv.subviews count] >= 3) { box = sv; break; }
        }
        // Keep composer row completely inside header bounds (zero overflow onto the first comment avatar!)
        CGFloat avSize = 32.0f;
        CGFloat avY = (H >= 88.0f) ? 46.0f : MAX(30.0f, H - avSize - 5.0f);
        UIView *av = nil;
        UIButton *inputBtn = nil;
        UILabel *inputLbl = nil;
        for (UIView *c in box.subviews) {
            if ([c isKindOfClass:NSClassFromString(@"YTImageView")] && c.bounds.size.width >= 24.0f && c.bounds.size.width <= 48.0f) {
                av = c;
            } else if ([c isKindOfClass:NSClassFromString(@"YTButton")] && c.bounds.size.width >= 200.0f) {
                inputBtn = (UIButton *)c;
            } else if ([c isKindOfClass:[UILabel class]] && c.frame.origin.y >= 30.0f && c.frame.origin.x >= 50.0f) {
                inputLbl = (UILabel *)c;
            }
        }
        if (av) {
            av.frame = CGRectMake(16.0f, avY, avSize, avSize);
            av.layer.cornerRadius = avSize / 2.0f;
            av.layer.masksToBounds = YES;
            av.clipsToBounds = YES;
        }
        if (inputBtn) {
            CGFloat bx = 60.0f;
            inputBtn.frame = CGRectMake(bx, avY - 1.0f, MAX(120.0f, W - bx - 16.0f), 34.0f);
            inputBtn.backgroundColor = dark ? [UIColor colorWithWhite:1.0f alpha:0.08f] : [UIColor colorWithWhite:0.0f alpha:0.05f];
            inputBtn.layer.cornerRadius = 17.0f;
            inputBtn.layer.borderWidth = 0.75f;
            inputBtn.layer.borderColor = (dark ? [UIColor colorWithWhite:1.0f alpha:0.12f] : [UIColor colorWithWhite:0.0f alpha:0.08f]).CGColor;
        }
        if (inputLbl) {
            CGRect lf = inputLbl.frame;
            lf.origin.x = 74.0f;
            lf.origin.y = avY + floor((32.0f - lf.size.height) / 2.0f);
            inputLbl.frame = lf;
        }
        UIView *sep = [me viewWithTag:0x7B24];
        if (!sep) {
            sep = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
            sep.tag = 0x7B24;
            sep.userInteractionEnabled = NO;
            [me addSubview:sep];
        }
        sep.frame = CGRectMake(16.0f, H - 0.5f, MAX(40.0f, W - 32.0f), 0.5f);
        sep.backgroundColor = dark ? [UIColor colorWithWhite:1.0f alpha:0.10f] : [UIColor colorWithWhite:0.0f alpha:0.08f];
    } @catch (NSException *e) {}
}
%end
%hook YTPlayerView
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        UIView *me = (UIView *)self;
        BOOL mini = (me.bounds.size.width > 10.0f && me.bounds.size.width <= 360.0f);
        if (mini) {
            BOOL dark = TRV13IsDarkModePad();
            if (fabs(me.layer.cornerRadius - 12.0f) > 0.5f) {
                me.layer.cornerRadius = 12.0f;
                me.layer.masksToBounds = YES;
                me.clipsToBounds = YES;
            }
            me.layer.borderWidth = 1.0f;
            me.layer.borderColor = (dark ? [UIColor colorWithWhite:1.0f alpha:0.20f] : [UIColor colorWithWhite:0.0f alpha:0.12f]).CGColor;
            if (me.superview && [me.superview isKindOfClass:NSClassFromString(@"YTWatchView")]) {
                TRV13StyleMiniPlayer(me.superview);
            }
        } else if (me.layer.cornerRadius != 0.0f) {
            me.layer.cornerRadius = 0.0f;
            me.layer.borderWidth = 0.0f;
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

// Keep Subscriptions top channel strip labels cleanly padded and truncated instead of colliding.
%hook YTChannelListSubMenuAvatarView
- (void)layoutSubviews {
    %orig;
    if (majorVersion() != 13 || [[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) return;
    @try {
        UIView *me = (UIView *)self;
        CGFloat w = me.bounds.size.width;
        if (w < 20.0f) return;
        for (UIView *sv in me.subviews) {
            if ([sv isKindOfClass:[UILabel class]]) {
                UILabel *l = (UILabel *)sv;
                l.lineBreakMode = NSLineBreakByTruncatingTail;
                l.textAlignment = NSTextAlignmentCenter;
                CGRect f = l.frame;
                if (f.origin.x < 3.0f || CGRectGetMaxX(f) > w - 3.0f) {
                    f.origin.x = 3.0f;
                    f.size.width = MAX(10.0f, w - 6.0f);
                    l.frame = f;
                }
            }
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
