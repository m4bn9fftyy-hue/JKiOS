// Added: entire file. See iosLauncher.h. Built with ARC
// (cmake_modules/config_platform_deps.cmake).

#ifdef TARGET_IOS

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <AVFoundation/AVFoundation.h>
#import <GameController/GameController.h>
#include <math.h>

#include "Platform/iOS/iosLauncher.h"

// ---------------------------------------------------------------------------
// Sounds, synthesised into in-memory 16-bit mono WAV files

static NSData* iosLauncher_Wav(int sampleRate, int count, float (^sample)(int i, float t))
{
    NSMutableData* d = [NSMutableData dataWithLength:44 + count * 2];
    uint8_t* p = (uint8_t*)d.mutableBytes;
    uint32_t dataBytes = (uint32_t)count * 2, riff = 36 + dataBytes, fmtLen = 16, rate = (uint32_t)sampleRate,
             byteRate = (uint32_t)sampleRate * 2;
    uint16_t pcm = 1, chans = 1, align = 2, bits = 16;
    memcpy(p, "RIFF", 4); memcpy(p + 4, &riff, 4); memcpy(p + 8, "WAVEfmt ", 8);
    memcpy(p + 16, &fmtLen, 4); memcpy(p + 20, &pcm, 2); memcpy(p + 22, &chans, 2);
    memcpy(p + 24, &rate, 4); memcpy(p + 28, &byteRate, 4); memcpy(p + 32, &align, 2);
    memcpy(p + 34, &bits, 2); memcpy(p + 36, "data", 4); memcpy(p + 40, &dataBytes, 4);
    int16_t* s = (int16_t*)(p + 44);
    for (int i = 0; i < count; i++) {
        float v = sample(i, (float)i / sampleRate);
        if (v > 1) v = 1;
        if (v < -1) v = -1;
        s[i] = (int16_t)(v * 30000);
    }
    return d;
}

// A blaster-like zap: a fast falling chirp with a little grit
static NSData* iosLauncher_ZapSound(void)
{
    const int rate = 44100, n = rate * 22 / 100;
    __block float phase = 0;
    __block uint32_t noise = 12345;
    return iosLauncher_Wav(rate, n, ^float(int i, float t) {
        float len = (float)n / rate, k = t / len;
        float freq = 2600.0f * powf(0.12f, k);
        phase += 2.0f * (float)M_PI * freq / rate;
        noise = noise * 1664525u + 1013904223u;
        float grit = ((noise >> 9) & 0xFFFF) / 32768.0f - 1.0f;
        float env = expf(-6.0f * k) * fminf(1.0f, t * 400.0f);
        return env * (0.75f * sinf(phase) + 0.18f * grit * (1.0f - k));
    });
}

// A saber-like ignition: a rising swell into a low buzzing hum
static NSData* iosLauncher_HumSound(void)
{
    const int rate = 44100, n = rate * 13 / 10;
    __block float p1 = 0, p2 = 0, p3 = 0;
    return iosLauncher_Wav(rate, n, ^float(int i, float t) {
        float len = (float)n / rate, k = t / len;
        float swell = t < 0.25f ? (t / 0.25f) : 1.0f;
        float f1 = 92.0f + 30.0f * expf(-t * 9.0f) + 1.5f * sinf(t * 7.0f);
        float sweep = 700.0f * expf(-t * 7.0f);
        p1 += 2.0f * (float)M_PI * f1 / rate;
        p2 += 2.0f * (float)M_PI * (f1 * 2.01f) / rate;
        p3 += 2.0f * (float)M_PI * (f1 + sweep) / rate;
        float buzz = sinf(p1) + 0.45f * sinf(p2) + 0.25f * (fmodf(p1, 2.0f * (float)M_PI) / (float)M_PI - 1.0f);
        float whoosh = 0.5f * sinf(p3) * expf(-t * 6.0f);
        float fade = k > 0.75f ? (1.0f - (k - 0.75f) / 0.25f) : 1.0f;
        return 0.45f * swell * fade * (buzz * 0.55f + whoosh);
    });
}

// The player's own sounds, if they've put them in the app's Documents:
// launcher-sounds/<name>.mp3 (ignite, hum, off, hyperspace, blaster,
// whoosh1..5). They're never part of the app itself. Without them the
// launcher uses the synthesised sounds above.
static AVAudioPlayer* iosLauncher_Player(NSString* name, NSData* fallback)
{
    NSString* docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString* path = [[docs stringByAppendingPathComponent:@"launcher-sounds"]
                      stringByAppendingPathComponent:[name stringByAppendingString:@".mp3"]];
    AVAudioPlayer* p = nil;
    if ([NSFileManager.defaultManager fileExistsAtPath:path]) {
        p = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:nil];
    }
    if (!p && fallback) {
        p = [[AVAudioPlayer alloc] initWithData:fallback error:nil];
    }
    [p prepareToPlay];
    return p;
}

// Sounds that must outlive the launcher (the hyperspace tail plays on while
// the game starts)
static NSMutableArray<AVAudioPlayer*>* iosLauncher_lingering;

// ---------------------------------------------------------------------------

@interface IosLauncherViewController : UIViewController
@property (nonatomic, assign) const iosLauncherGame* games;
@property (nonatomic, assign) int count;
@property (nonatomic, assign) int selected;
@property (nonatomic, assign) int chosenId;
@property (nonatomic, assign) BOOL busy;
@end

@implementation IosLauncherViewController {
    NSMutableArray<UIView*>* _rows;
    UIView* _list;
    CAEmitterLayer* _stars;
    AVAudioPlayer* _zap;       // blaster (move)
    NSArray<AVAudioPlayer*>* _whooshes; // saber swings (move)
    AVAudioPlayer* _ignite;    // launcher opens
    AVAudioPlayer* _hum;       // loops while the launcher is open
    AVAudioPlayer* _off;       // choosing: the saber shuts off
    AVAudioPlayer* _hyperspace; // then the jump
    BOOL _customSounds;
    CALayer* _blade;           // the lit saber under the selected game
    CADisplayLink* _padLink;
    float _lastPadY;
    BOOL _padADown;
    double _padRepeatAt;
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.chosenId = -1;
    self.view.backgroundColor = UIColor.blackColor;

    // Starfield: slow drifting stars from the far side
    _stars = [CAEmitterLayer layer];
    _stars.emitterShape = kCAEmitterLayerRectangle;
    _stars.renderMode = kCAEmitterLayerAdditive;
    CAEmitterCell* star = [CAEmitterCell emitterCell];
    UIGraphicsImageRenderer* r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(6, 6)];
    star.contents = (__bridge id)[r imageWithActions:^(UIGraphicsImageRendererContext* c) {
        [UIColor.whiteColor setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(1, 1, 4, 4)] fill];
    }].CGImage;
    star.birthRate = 40;
    star.lifetime = 14;
    star.velocity = 14;
    star.velocityRange = 10;
    star.emissionLongitude = M_PI;
    star.scale = 0.35;
    star.scaleRange = 0.3;
    star.alphaRange = 0.6;
    star.alphaSpeed = -0.05;
    _stars.emitterCells = @[ star ];
    [self.view.layer addSublayer:_stars];

    UILabel* title = [[UILabel alloc] init];
    title.text = @"J K i O S";
    title.font = [UIFont systemFontOfSize:34 weight:UIFontWeightHeavy];
    title.textColor = [UIColor colorWithRed:1.0 green:0.86 blue:0.25 alpha:1];
    title.layer.shadowColor = title.textColor.CGColor;
    title.layer.shadowRadius = 10;
    title.layer.shadowOpacity = 0.8;
    title.layer.shadowOffset = CGSizeZero;
    title.tag = 100;
    [self.view addSubview:title];

    UILabel* hint = [[UILabel alloc] init];
    hint.text = @"Tap a game  ·  or D-pad + A";
    hint.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    hint.textColor = [UIColor colorWithWhite:0.75 alpha:1];
    hint.tag = 101;
    [self.view addSubview:hint];

    _list = [[UIView alloc] init];
    [self.view addSubview:_list];
    _rows = [NSMutableArray array];
    for (int i = 0; i < self.count; i++) {
        UIView* row = [[UIView alloc] init];
        row.layer.cornerRadius = 10;
        row.layer.borderWidth = 1;
        row.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        row.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.7];
        UILabel* t = [[UILabel alloc] init];
        t.text = [NSString stringWithUTF8String:self.games[i].title];
        t.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
        t.textColor = UIColor.whiteColor;
        t.tag = 1;
        [row addSubview:t];
        UILabel* s = [[UILabel alloc] init];
        s.text = self.games[i].subtitle ? [NSString stringWithUTF8String:self.games[i].subtitle] : @"";
        s.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
        s.textColor = [UIColor colorWithWhite:0.7 alpha:1];
        s.tag = 2;
        [row addSubview:s];
        row.tag = 1000 + i;
        [row addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(rowTapped:)]];
        [_list addSubview:row];
        [_rows addObject:row];
    }

    NSError* err = nil;
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryAmbient error:&err];
    [[AVAudioSession sharedInstance] setActive:YES error:&err];
    _ignite = iosLauncher_Player(@"ignite", iosLauncher_HumSound());
    _hum = iosLauncher_Player(@"hum", nil);
    _customSounds = (_hum != nil);
    _hum.numberOfLoops = -1;
    _hum.volume = 0;
    _zap = iosLauncher_Player(@"blaster", iosLauncher_ZapSound());
    if (_customSounds) _zap.volume = 0.3; // under the saber whooshes
    NSMutableArray* whooshes = [NSMutableArray array];
    for (int i = 1; i <= 5; i++) {
        AVAudioPlayer* w = iosLauncher_Player([NSString stringWithFormat:@"whoosh%d", i], nil);
        if (w) [whooshes addObject:w];
    }
    _whooshes = whooshes;
    _off = iosLauncher_Player(@"off", nil);
    _hyperspace = iosLauncher_Player(@"hyperspace", nil);

    // The saber under the selected game
    _blade = [CALayer layer];
    _blade.anchorPoint = CGPointMake(0, 0.5);
    _blade.cornerRadius = 2.5;
    _blade.backgroundColor = UIColor.whiteColor.CGColor;
    _blade.shadowColor = [UIColor colorWithRed:0.25 green:0.7 blue:1 alpha:1].CGColor;
    _blade.shadowRadius = 9;
    _blade.shadowOpacity = 1;
    _blade.shadowOffset = CGSizeZero;
    CABasicAnimation* flicker = [CABasicAnimation animationWithKeyPath:@"shadowRadius"];
    flicker.fromValue = @8;
    flicker.toValue = @12;
    flicker.duration = 0.06;
    flicker.autoreverses = YES;
    flicker.repeatCount = HUGE_VALF;
    [_blade addAnimation:flicker forKey:@"flicker"];
    [self.view.layer addSublayer:_blade];

    _padLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(pollPad)];
    [_padLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (CGRect)bladeFrameForRow:(int)i
{
    CGRect rf = [_list convertRect:_rows[i].frame toView:self.view];
    return CGRectMake(rf.origin.x + 12, CGRectGetMaxY(rf) - 4, rf.size.width - 24, 5);
}

- (void)placeBlade:(BOOL)animated
{
    CGRect f = [self bladeFrameForRow:self.selected];
    [CATransaction begin];
    [CATransaction setDisableActions:!animated];
    [CATransaction setAnimationDuration:0.16];
    _blade.bounds = CGRectMake(0, 0, f.size.width, f.size.height);
    _blade.position = CGPointMake(f.origin.x, CGRectGetMidY(f));
    [CATransaction commit];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    // The saber ignites as the launcher opens, then hums while it's open
    [self placeBlade:NO];
    CABasicAnimation* ignite = [CABasicAnimation animationWithKeyPath:@"transform.scale.x"];
    ignite.fromValue = @0.0;
    ignite.toValue = @1.0;
    ignite.duration = 0.35;
    ignite.beginTime = CACurrentMediaTime() + 0.3;
    ignite.fillMode = kCAFillModeBackwards;
    ignite.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [_blade addAnimation:ignite forKey:@"ignite"];
    [_ignite play];
    if (_hum) {
        [_hum playAtTime:_hum.deviceCurrentTime + 0.6];
        [_hum setVolume:1.0 fadeDuration:1.2];
    }
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGRect b = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    _stars.frame = b;
    _stars.emitterPosition = CGPointMake(b.size.width + 10, b.size.height / 2);
    _stars.emitterSize = CGSizeMake(4, b.size.height);

    UIView* title = [self.view viewWithTag:100];
    UIView* hint = [self.view viewWithTag:101];
    [title sizeToFit];
    [hint sizeToFit];
    CGFloat top = safe.top + 18;
    title.center = CGPointMake(b.size.width / 2, top + title.bounds.size.height / 2);
    hint.center = CGPointMake(b.size.width / 2, b.size.height - safe.bottom - 14 - hint.bounds.size.height / 2);

    CGFloat listTop = CGRectGetMaxY(title.frame) + 14;
    CGFloat listBottom = CGRectGetMinY(hint.frame) - 10;
    CGFloat width = MIN(560, b.size.width - safe.left - safe.right - 40);
    CGFloat gap = 8;
    CGFloat rowH = MIN(64, (listBottom - listTop - gap * (self.count - 1)) / MAX(1, self.count));
    _list.frame = CGRectMake((b.size.width - width) / 2, listTop, width, rowH * self.count + gap * (self.count - 1));
    for (int i = 0; i < self.count; i++) {
        UIView* row = _rows[i];
        row.frame = CGRectMake(0, i * (rowH + gap), width, rowH);
        UILabel* t = (UILabel*)[row viewWithTag:1];
        UILabel* s = (UILabel*)[row viewWithTag:2];
        t.frame = CGRectMake(18, rowH * 0.12, width - 36, rowH * 0.5);
        s.frame = CGRectMake(18, rowH * 0.58, width - 36, rowH * 0.32);
    }
    [self highlight];
    [self placeBlade:NO];
}

- (void)highlight
{
    for (int i = 0; i < self.count; i++) {
        UIView* row = _rows[i];
        BOOL on = (i == self.selected);
        row.layer.borderColor = on ? [UIColor colorWithRed:0.35 green:0.75 blue:1 alpha:1].CGColor
                                   : [UIColor colorWithWhite:1 alpha:0.12].CGColor;
        row.layer.borderWidth = on ? 2 : 1;
        row.layer.shadowColor = [UIColor colorWithRed:0.35 green:0.75 blue:1 alpha:1].CGColor;
        row.layer.shadowRadius = on ? 12 : 0;
        row.layer.shadowOpacity = on ? 0.7 : 0;
        row.layer.shadowOffset = CGSizeZero;
    }
}

// A blaster bolt from the old selection to the new one
- (void)moveTo:(int)index
{
    if (self.busy || index < 0 || index >= self.count || index == self.selected) return;
    UIView* from = _rows[self.selected];
    UIView* to = _rows[index];
    CGPoint a = [_list convertPoint:CGPointMake(CGRectGetMinX(from.frame) + 30, CGRectGetMidY(from.frame)) toView:self.view];
    CGPoint z = [_list convertPoint:CGPointMake(CGRectGetMinX(to.frame) + 30, CGRectGetMidY(to.frame)) toView:self.view];

    CALayer* bolt = [CALayer layer];
    bolt.bounds = CGRectMake(0, 0, 34, 5);
    bolt.cornerRadius = 2.5;
    bolt.backgroundColor = [UIColor colorWithRed:1 green:0.92 blue:0.88 alpha:1].CGColor;
    bolt.shadowColor = [UIColor colorWithRed:1 green:0.15 blue:0.1 alpha:1].CGColor;
    bolt.shadowRadius = 7;
    bolt.shadowOpacity = 1;
    bolt.shadowOffset = CGSizeZero;
    bolt.position = a;
    bolt.transform = CATransform3DMakeRotation(atan2(z.y - a.y, z.x - a.x + 0.001) , 0, 0, 1);
    [self.view.layer addSublayer:bolt];

    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ [bolt removeFromSuperlayer]; }];
    CABasicAnimation* move = [CABasicAnimation animationWithKeyPath:@"position"];
    move.fromValue = [NSValue valueWithCGPoint:a];
    move.toValue = [NSValue valueWithCGPoint:z];
    move.duration = 0.14;
    move.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    bolt.position = z;
    [bolt addAnimation:move forKey:@"move"];
    CABasicAnimation* fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1;
    fade.toValue = @0;
    fade.beginTime = CACurrentMediaTime() + 0.14;
    fade.duration = 0.08;
    fade.fillMode = kCAFillModeForwards;
    fade.removedOnCompletion = NO;
    [bolt addAnimation:fade forKey:@"fade"];
    [CATransaction commit];

    _zap.currentTime = 0;
    [_zap play];
    if (_whooshes.count) {
        AVAudioPlayer* w = _whooshes[arc4random_uniform((uint32_t)_whooshes.count)];
        w.currentTime = 0;
        [w play];
    }
    self.selected = index;
    [self highlight];
    [self placeBlade:YES];
    UIImpactFeedbackGenerator* tick = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [tick impactOccurred];
}

// Choosing: the saber shuts off, then the jump to lightspeed. Timed to the
// sounds: "off" (~1.4 s, loudest 0.3-0.9 s) and "hyperspace" (~5.6 s:
// builds to 1.5 s, surges 1.6-2.5 s, fades out by ~4.8 s). The game starts
// at the surge's peak; the rest of the sound plays on over it.
static const double kOffToJump = 1.0;    // hyperspace starts this long after choosing
static const double kJumpBuild = 1.55;   // star trails grow until here (hyperspace time)
static const double kJumpFlash = 2.45;   // full blue-white flash (hyperspace time)
static const double kJumpDone = 2.75;    // the game takes over

- (void)choose
{
    if (self.busy) return;
    self.busy = YES;
    [_hum setVolume:0 fadeDuration:0.35];
    [_off play];
    UIImpactFeedbackGenerator* thud = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
    [thud impactOccurred];

    // The blade retracts with the "off" sound's body (0.3-0.9 s)
    CABasicAnimation* retract = [CABasicAnimation animationWithKeyPath:@"transform.scale.x"];
    retract.fromValue = @1.0;
    retract.toValue = @0.0;
    retract.beginTime = CACurrentMediaTime() + 0.25;
    retract.duration = 0.65;
    retract.fillMode = kCAFillModeForwards;
    retract.removedOnCompletion = NO;
    retract.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    [_blade addAnimation:retract forKey:@"retract"];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kOffToJump * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self lightspeed];
    });
}

- (void)lightspeed
{
    CGRect b = self.view.bounds;
    CGPoint c = CGPointMake(b.size.width / 2, b.size.height / 2);
    if (_hyperspace) {
        [_hyperspace play];
        if (!iosLauncher_lingering) iosLauncher_lingering = [NSMutableArray array];
        [iosLauncher_lingering addObject:_hyperspace];
    }
    [_hum stop];
    _stars.birthRate = 0;
    [UIView animateWithDuration:0.4 animations:^{
        self->_list.alpha = 0;
        [self.view viewWithTag:100].alpha = 0;
        [self.view viewWithTag:101].alpha = 0;
    }];

    // Deep space turns blue as the jump builds
    UIView* tint = [[UIView alloc] initWithFrame:b];
    tint.backgroundColor = [UIColor colorWithRed:0.03 green:0.1 blue:0.35 alpha:1];
    tint.alpha = 0;
    [self.view insertSubview:tint atIndex:0];
    [UIView animateWithDuration:kJumpFlash - 0.6 delay:0.6 options:UIViewAnimationOptionCurveEaseIn animations:^{
        tint.alpha = 0.9;
    } completion:nil];

    // Star trails: points that stretch slowly at first, then streak past
    CALayer* streaks = [CALayer layer];
    streaks.frame = b;
    [self.view.layer addSublayer:streaks];
    CGFloat maxR = hypot(b.size.width, b.size.height) / 2;
    double total = kJumpFlash + 0.1;
    NSArray* times = @[ @0.0, @(kJumpBuild / total), @1.0 ];
    for (int i = 0; i < 180; i++) {
        double ang = (double)arc4random_uniform(10000) / 10000.0 * 2 * M_PI;
        CGFloat r0 = 15 + arc4random_uniform((uint32_t)(maxR * 0.9));
        CGFloat bright = 0.75 + arc4random_uniform(25) / 100.0;
        CALayer* s = [CALayer layer];
        s.anchorPoint = CGPointMake(0, 0.5);
        s.bounds = CGRectMake(0, 0, 2, 1.6);
        s.backgroundColor = [UIColor colorWithRed:0.75 * bright green:0.88 * bright blue:1.0 alpha:1].CGColor;
        s.shadowColor = [UIColor colorWithRed:0.4 green:0.65 blue:1 alpha:1].CGColor;
        s.shadowRadius = 2;
        s.shadowOpacity = 0.9;
        s.shadowOffset = CGSizeZero;
        s.position = CGPointMake(c.x + cos(ang) * r0, c.y + sin(ang) * r0);
        s.transform = CATransform3DMakeRotation(ang, 0, 0, 1);
        [streaks addSublayer:s];

        CGFloat rBuild = r0 * 1.15;
        CGFloat rEnd = r0 + maxR * 1.3;
        CAKeyframeAnimation* len = [CAKeyframeAnimation animationWithKeyPath:@"bounds.size.width"];
        len.values = @[ @2, @(r0 * 0.35 + 6), @(maxR * 1.6) ];
        len.keyTimes = times;
        CAKeyframeAnimation* pos = [CAKeyframeAnimation animationWithKeyPath:@"position"];
        pos.values = @[ [NSValue valueWithCGPoint:s.position],
                        [NSValue valueWithCGPoint:CGPointMake(c.x + cos(ang) * rBuild, c.y + sin(ang) * rBuild)],
                        [NSValue valueWithCGPoint:CGPointMake(c.x + cos(ang) * rEnd, c.y + sin(ang) * rEnd)] ];
        pos.keyTimes = times;
        CAMediaTimingFunction* slow = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
        CAMediaTimingFunction* surge = [CAMediaTimingFunction functionWithControlPoints:0.8 :0 :1 :1];
        len.timingFunctions = @[ slow, surge ];
        pos.timingFunctions = @[ slow, surge ];
        CAAnimationGroup* g = [CAAnimationGroup animation];
        g.animations = @[ len, pos ];
        g.duration = total;
        g.fillMode = kCAFillModeForwards;
        g.removedOnCompletion = NO;
        [s addAnimation:g forKey:@"jump"];
    }

    // The blue-white flash at the surge's peak, then the game
    UIView* flash = [[UIView alloc] initWithFrame:b];
    flash.backgroundColor = [UIColor colorWithRed:0.82 green:0.9 blue:1 alpha:1];
    flash.alpha = 0;
    [self.view addSubview:flash];
    [UIView animateWithDuration:0.3 delay:kJumpFlash - 0.3 options:UIViewAnimationOptionCurveEaseIn animations:^{
        flash.alpha = 1;
    } completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kJumpDone * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.chosenId = self.games[self.selected].id;
    });
}

- (void)rowTapped:(UITapGestureRecognizer*)g
{
    int index = (int)g.view.tag - 1000;
    if (self.busy) return;
    if (index != self.selected) {
        [self moveTo:index];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [self choose];
        });
    } else {
        [self choose];
    }
}

- (void)pollPad
{
    if (self.busy) return;
    for (GCController* c in GCController.controllers) {
        GCExtendedGamepad* p = c.extendedGamepad;
        if (!p) continue;
        float y = p.dpad.yAxis.value;
        if (fabsf(p.leftThumbstick.yAxis.value) > fabsf(y)) y = p.leftThumbstick.yAxis.value;
        double now = CACurrentMediaTime();
        int dir = y > 0.5f ? -1 : (y < -0.5f ? 1 : 0);
        if (dir && (fabsf(_lastPadY) < 0.5f || now >= _padRepeatAt)) {
            [self moveTo:self.selected + dir];
            _padRepeatAt = now + (fabsf(_lastPadY) < 0.5f ? 0.4 : 0.15);
        }
        _lastPadY = y;
        BOOL a = p.buttonA.isPressed;
        if (a && !_padADown) [self choose];
        _padADown = a;
        return;
    }
}

- (void)stop
{
    [_padLink invalidate];
    _padLink = nil;
    [_zap stop];
    [_hum stop];
    // (_hyperspace plays on: iosLauncher_lingering keeps it)
}

@end

static UIWindowScene* iosLauncher_Scene(void)
{
    for (UIScene* s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) return (UIWindowScene*)s;
    }
    return nil;
}

int iosLauncher_Choose(const iosLauncherGame* games, int count, int selectedIndex)
{
    if (!games || count <= 0) return -1;
    @autoreleasepool {
        // The scene can connect a moment after launch
        UIWindowScene* scene = iosLauncher_Scene();
        for (int i = 0; i < 300 && !scene; i++) {
            [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
            scene = iosLauncher_Scene();
        }
        if (!scene) return -1;

        IosLauncherViewController* vc = [[IosLauncherViewController alloc] init];
        vc.games = games;
        vc.count = count;
        vc.selected = (selectedIndex >= 0 && selectedIndex < count) ? selectedIndex : 0;
        UIWindow* window = [[UIWindow alloc] initWithWindowScene:scene];
        window.rootViewController = vc;
        window.windowLevel = UIWindowLevelNormal + 1;
        [window makeKeyAndVisible];

        while (vc.chosenId < 0) {
            @autoreleasepool {
                [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            }
        }
        int chosen = vc.chosenId;
        [vc stop];
        window.hidden = YES;
        window.rootViewController = nil;
        return chosen;
    }
}

#endif // TARGET_IOS
