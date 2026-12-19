#import "RetroEngine.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#include <dlfcn.h>
#include "CoreOptions.hpp"
#include <string>
#include <memory>
#include "libretro.h"
#include "FrameAudio.hpp"
#include "VideoAspect.hpp"
#include "AnalogInput.hpp"
#include "JoypadButtons.hpp"
#include "ComputerInput.hpp"
#include "DiskControl.hpp"
#include "BeebAudio.hpp"
#import "RetroVideoView.h"
#include <cstdarg>
#include <cstdio>

struct CoreAPI {
    decltype(&retro_init) init;
    decltype(&retro_deinit) deinit;
    decltype(&retro_api_version) api_version;
    decltype(&retro_set_environment) set_environment;
    decltype(&retro_set_video_refresh) set_video_refresh;
    decltype(&retro_set_audio_sample) set_audio_sample;
    decltype(&retro_set_audio_sample_batch) set_audio_sample_batch;
    decltype(&retro_set_input_poll) set_input_poll;
    decltype(&retro_set_input_state) set_input_state;
    decltype(&retro_get_system_info) get_system_info;
    decltype(&retro_get_system_av_info) get_system_av_info;
    decltype(&retro_set_controller_port_device) set_controller_port_device;
    decltype(&retro_load_game) load_game;
    decltype(&retro_unload_game) unload_game;
    decltype(&retro_run) run;
    decltype(&retro_reset) reset;
    decltype(&retro_serialize_size) serialize_size;
    decltype(&retro_serialize) serialize;
    decltype(&retro_unserialize) unserialize;
    decltype(&retro_get_memory_data) get_memory_data;
    decltype(&retro_get_memory_size) get_memory_size;
};
struct CoreContext {
    void* handle=nullptr;
    CoreAPI api{};
    bool initialized=false, loaded=false, hasRun=false;
    std::string system, save, game, corePath;
    CoreOptions options;
    retro_core_options_update_display_callback_t updateDisplay = nullptr;
    ComputerInput computer;
    DiskControl disks;
    bool isComputer=false, isBBC=false, decimateAudio=false;
    bool fastForward=false;
    BeebAudio beebAudio;
    unsigned tabFrames = 0;
    std::vector<uint8_t> rom, pixels;
    unsigned pixelFormat=RETRO_PIXEL_FORMAT_0RGB1555;
    JoypadButtons buttons[4]{};
    AnalogInput analog;
    retro_hw_render_callback hardware{};
    bool hardwareReady=false, audioChanged=false;
    std::string name;
    unsigned rotation=0;
    double fps=60, sampleRate=48000, aspect=4.0/3;
    std::shared_ptr<AudioRing> audio=std::make_shared<AudioRing>();
};
static CoreContext* active=nullptr;
static __weak RetroEngine* frontend=nil;

@interface RetroEngine () {
    std::unique_ptr<CoreContext> _core;
    CADisplayLink *_displayLink;
    AVAudioEngine *_audioEngine;
    AVAudioSourceNode *_audioSource;
    RetroVideoView *_videoView;
    double _lastTime, _accumulator, _lastDisplayAspect;
    BOOL _running;
}
- (void)render:(const void*)data width:(unsigned)width height:(unsigned)height pitch:(size_t)pitch;
- (BOOL)configureHardware:(retro_hw_render_callback*)callback;
- (void)applyAVInfo:(const retro_system_av_info*)av;
- (void)applyGeometry:(const retro_game_geometry*)geometry;
- (void)updateDisplayGeometry;
- (uintptr_t)framebuffer;
- (void)presentWidth:(unsigned)width height:(unsigned)height;
- (BOOL)prepareStateOperation;
@end

static uintptr_t currentFramebuffer() { return [frontend framebuffer]; }
static retro_proc_address_t getProcAddress(const char* symbol) {
    return reinterpret_cast<retro_proc_address_t>(dlsym(RTLD_DEFAULT,symbol));
}
static void coreLog(enum retro_log_level level,const char* format,...) {
    if(level<RETRO_LOG_WARN || !format) return;
    va_list args; va_start(args,format); vfprintf(stderr,format,args); va_end(args);
}
static const char* forcedOption(const char* key) {
    if(!active || active->name!="mupen64plus_next") return nullptr;
    if(!strcmp(key,"mupen64plus-cpucore")) return "cached_interpreter";
    if(!strcmp(key,"mupen64plus-rdp-plugin")) return "gliden64";
    if(!strcmp(key,"mupen64plus-rsp-plugin")) return "hle";
    if(!strcmp(key,"mupen64plus-ThreadedRenderer")) return "False";
    if(!strcmp(key,"mupen64plus-43screensize")) return "640x480";
    return nullptr;
}
static bool environment(unsigned command, void* data) {
    if(!active) return false;
    switch(command) {
        case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY: *static_cast<const char**>(data)=active->system.c_str(); return true;
        case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY: *static_cast<const char**>(data)=active->save.c_str(); return true;
        case RETRO_ENVIRONMENT_GET_LIBRETRO_PATH: *static_cast<const char**>(data)=active->corePath.c_str(); return true;
        case RETRO_ENVIRONMENT_GET_CAN_DUPE: *static_cast<bool*>(data)=true; return true;
        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: {
            unsigned value=*static_cast<unsigned*>(data); if(value>2) return false;
            active->pixelFormat=value; return true;
        }
        case RETRO_ENVIRONMENT_GET_LOG_INTERFACE: static_cast<retro_log_callback*>(data)->log=coreLog; return true;
        case RETRO_ENVIRONMENT_SET_HW_RENDER: return [frontend configureHardware:static_cast<retro_hw_render_callback*>(data)];
        case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO: [frontend applyAVInfo:static_cast<retro_system_av_info*>(data)]; return true;
        case RETRO_ENVIRONMENT_SET_ROTATION: active->rotation=*static_cast<unsigned*>(data)%4; return true;
        case RETRO_ENVIRONMENT_SET_GEOMETRY: {
            [frontend applyGeometry:static_cast<retro_game_geometry*>(data)]; return true;
        }
        case RETRO_ENVIRONMENT_SET_VARIABLES:
            active->options.replace(static_cast<const retro_variable*>(data));
            return true;
        case RETRO_ENVIRONMENT_SET_VARIABLE: {
            // PUAE and VICE can remap RetroPad keys from their own keyboard.
            if (!active->isComputer) return false;
            if (!data) return true;
            const auto* v = static_cast<const retro_variable*>(data);
            return v->key && *v->key && v->value && *v->value && active->options.set(v->key,v->value);
        }
        case RETRO_ENVIRONMENT_GET_VARIABLE: {
            if (!data) return true;
            auto* v = static_cast<retro_variable*>(data);
            if (!v->key) return false;
            if (const char* forced = forcedOption(v->key)) { v->value = forced; return true; }
            auto found = active->options.definitions.find(v->key);
            v->value = found == active->options.definitions.end() ? nullptr : found->second.value.c_str();
            return v->value != nullptr;
        }
        case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
            *static_cast<bool*>(data) = std::exchange(active->options.changed, false);
            return true;
        case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION: *static_cast<unsigned*>(data)=2; return true;
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS:
            active->options.replace(static_cast<const retro_core_option_definition*>(data));
            return true;
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_INTL:
            return environment(RETRO_ENVIRONMENT_SET_CORE_OPTIONS, data ? static_cast<retro_core_options_intl*>(data)->us : nullptr);
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2: {
            auto* options = static_cast<const retro_core_options_v2*>(data);
            active->options.replace(options ? options->definitions : nullptr);
            return false; // Registered successfully, displayed as a flat list.
        }
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2_INTL:
            return environment(RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2, data ? static_cast<retro_core_options_v2_intl*>(data)->us : nullptr);
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_DISPLAY: {
            auto* display = static_cast<const retro_core_option_display*>(data);
            if (display && display->key) {
                auto found = active->options.definitions.find(display->key);
                if (found != active->options.definitions.end()) found->second.visible = display->visible;
            }
            return true;
        }
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_UPDATE_DISPLAY_CALLBACK:
            active->updateDisplay = data ? static_cast<const retro_core_options_update_display_callback*>(data)->callback : nullptr;
            return true;
        case RETRO_ENVIRONMENT_SET_KEYBOARD_CALLBACK:
            if (!active->isComputer && active->name != "mamearcade") return false;
            active->computer.callback = data ? static_cast<const retro_keyboard_callback*>(data)->callback : nullptr;
            return true;
        case RETRO_ENVIRONMENT_GET_DISK_CONTROL_INTERFACE_VERSION:
            if (!active->isComputer || !data) return false;
            *static_cast<unsigned*>(data) = 1;
            return true;
        case RETRO_ENVIRONMENT_SET_DISK_CONTROL_INTERFACE:
            return active->isComputer && active->disks.install(static_cast<const retro_disk_control_callback*>(data));
        case RETRO_ENVIRONMENT_SET_DISK_CONTROL_EXT_INTERFACE:
            return active->isComputer && active->disks.install(static_cast<const retro_disk_control_ext_callback*>(data));
        case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS: return true;
        case RETRO_ENVIRONMENT_GET_INPUT_DEVICE_CAPABILITIES: {
            if (!data) return false;
            uint64_t devices = (1ULL << RETRO_DEVICE_JOYPAD) | (1ULL << RETRO_DEVICE_ANALOG);
            if (active->isComputer) devices |= (1ULL << RETRO_DEVICE_KEYBOARD) | (1ULL << RETRO_DEVICE_MOUSE);
            *static_cast<uint64_t*>(data) = devices;
            return true;
        }
        case RETRO_ENVIRONMENT_GET_LANGUAGE: *static_cast<unsigned*>(data)=RETRO_LANGUAGE_ENGLISH; return true;
        case RETRO_ENVIRONMENT_GET_FASTFORWARDING:
            if (!data) return false;
            *static_cast<bool*>(data) = active->fastForward;
            return true;
        case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS: {
            if (active->name != "fbneo" || !frontend.arcadeInputsChanged) return true;
            // The core emits P1 inputs in driver order, followed by optional
            // combination macros. Copy the IDs before it frees the descriptors.
            NSMutableArray<NSNumber *> *ids = [NSMutableArray array];
            for (auto *d = static_cast<const retro_input_descriptor *>(data); d && d->description; ++d) {
                if (d->port || d->index || d->device != RETRO_DEVICE_JOYPAD ||
                    d->id >= 16 || (d->id >= 2 && d->id <= 7)) continue;
                NSString *name = [NSString stringWithUTF8String:d->description];
                if (!name.length || [name hasPrefix:@"Buttons "] || [name containsString:@"(Fake)"] ||
                    [@[@"Select", @"Start", @"Coin", @"Reset", @"Service", @"Test", @"Diagnostics"] containsObject:name]) continue;
                NSNumber *button = @(d->id);
                if (![ids containsObject:button]) [ids addObject:button];
            }
            frontend.arcadeInputsChanged([ids copy]);
            return true;
        }
        case RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
        case RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME: return true;
        case RETRO_ENVIRONMENT_SET_MESSAGE: {
            auto* m=static_cast<retro_message*>(data); NSString* message=m->msg?@(m->msg):@"";
            dispatch_async(dispatch_get_main_queue(), ^{ if(frontend.messageHandler) frontend.messageHandler(message); }); return true;
        }
        case RETRO_ENVIRONMENT_SHUTDOWN: dispatch_async(dispatch_get_main_queue(), ^{ [frontend pause]; if(frontend.messageHandler) frontend.messageHandler(@"The game engine stopped."); }); return true;
        default: return false; // Unsupported extensions stay explicitly unavailable.
    }
}
static void video(const void* data,unsigned w,unsigned h,size_t pitch) {
    if(data==RETRO_HW_FRAME_BUFFER_VALID) [frontend presentWidth:w height:h];
    else if(data) [frontend render:data width:w height:h pitch:pitch];
}
static size_t audioBatch(const int16_t* data,size_t frames) {
    if (active && !active->fastForward && data && frames) {
        if (active->decimateAudio) active->beebAudio.push(*active->audio, data, frames);
        else active->audio->push(data,frames);
    }
    return frames;
}
static void audioSample(int16_t left,int16_t right) { int16_t s[2]={left,right}; audioBatch(s,1); }
static void inputPoll() {}
static int16_t inputState(unsigned port,unsigned device,unsigned index,unsigned id) {
    if(!active || port>=4) return 0;
    if (active->isComputer && !port && !index) {
        if ((device & RETRO_DEVICE_MASK) == RETRO_DEVICE_KEYBOARD) return active->computer.key(id);
        if ((device & RETRO_DEVICE_MASK) == RETRO_DEVICE_MOUSE) return active->computer.mouseState(id);
    }
    if ((device & RETRO_DEVICE_MASK) == RETRO_DEVICE_ANALOG) {
        auto axis = active->analog.get(port,index,id);
        if (active->isBBC && index == RETRO_DEVICE_INDEX_ANALOG_LEFT)
            return ComputerInput::bbcAxis(id,axis,active->buttons[port].state());
        return axis;
    }
    if((device&RETRO_DEVICE_MASK)!=RETRO_DEVICE_JOYPAD) return 0;
    const auto state = active->buttons[port].state();
    if(id==RETRO_DEVICE_ID_JOYPAD_MASK) return state;
    return id<16 ? ((state>>id)&1) : 0;
}

static NSString* optionString(const std::string& text) {
    return [NSString stringWithUTF8String:text.c_str()] ?: [NSString stringWithCString:text.c_str() encoding:NSISOLatin1StringEncoding];
}

@implementation LREmulatorOption
- (instancetype)initWithKey:(const std::string&)key option:(const CoreOption&)option {
    if ((self = [super init])) {
        _key = optionString(key);
        _title = optionString(option.title);
        _helpText = optionString(option.info);
        _value = optionString(option.value);
        NSMutableArray *values = [NSMutableArray array], *labels = [NSMutableArray array];
        for (const auto& choice : option.choices) {
            [values addObject:optionString(choice.first)];
            [labels addObject:optionString(choice.second)];
        }
        _values = [values copy];
        _labels = [labels copy];
    }
    return self;
}
@end

@implementation RetroEngine
- (instancetype)init {
    if((self=[super init])) {
        _videoView=[[RetroVideoView alloc] init];
    } return self;
}
- (UIView*)videoView { return _videoView; }
- (uintptr_t)framebuffer { return [_videoView framebuffer]; }
- (BOOL)configureHardware:(retro_hw_render_callback*)callback {
    if(!_core || ![_videoView configureHardware:callback]) return NO;
    callback->get_current_framebuffer=currentFramebuffer;
    callback->get_proc_address=getProcAddress;
    _core->hardware=*callback;
    return YES;
}
- (void)applyGeometry:(const retro_game_geometry*)geometry {
    if(!_core || !geometry->base_width || !geometry->base_height) return;
    _core->aspect=geometry->aspect_ratio>0?geometry->aspect_ratio:double(geometry->base_width)/geometry->base_height;
    [self updateDisplayGeometry];
}
- (void)updateDisplayGeometry {
    if (!_core) return;
    const double framebufferAspect=LightRetroVideo::aspectBeforeRotation(
        _core->name, _core->aspect, _core->rotation);
    [_videoView setAspect:framebufferAspect rotation:_core->rotation];
    const double displayAspect=(_core->rotation%2)?1.0/framebufferAspect:framebufferAspect;
    if (displayAspect>0 && std::isfinite(displayAspect) && displayAspect!=_lastDisplayAspect) {
        _lastDisplayAspect=displayAspect;
        if (self.displayAspectChanged) self.displayAspectChanged(displayAspect);
    }
}
- (void)applyAVInfo:(const retro_system_av_info*)av {
    if(!_core) return;
    _core->fps=av->timing.fps>1 && av->timing.fps<300?av->timing.fps:60;
    double rate=av->timing.sample_rate>1000 && av->timing.sample_rate<=192000?av->timing.sample_rate:48000;
    _core->decimateAudio = _core->isBBC && av->timing.sample_rate == 250000;
    if (_core->decimateAudio) rate = 50000;
    if(rate!=_core->sampleRate) { _core->sampleRate=rate; _core->audioChanged=true; }
    [self applyGeometry:&av->geometry];
}
- (void)presentWidth:(unsigned)width height:(unsigned)height {
    if(!_core || !_core->hardwareReady) return;
    [self updateDisplayGeometry];
    [_videoView presentWidth:width height:height];
}
- (double)aspectRatio { return _core?_core->aspect:4.0/3; }
- (BOOL)running { return _running; }
- (NSString*)loadCore:(NSString*)core game:(NSString*)game system:(NSString*)system save:(NSString*)save {
    [self stop];
    if(active) return @"Another game is already running.";
    NSString* binary=[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.framework/%@",core,core]];
    _core=std::make_unique<CoreContext>();
    _core->name=core.UTF8String;
    _core->isBBC = _core->name == "b2";
    _core->isComputer = _core->isBBC || _core->name == "puae" || _core->name == "vice_x64";
    // All joypad keys in b2 default to None. Provide common BBC arcade
    // bindings, then allow each game's saved settings to override them.
    if (_core->isBBC) _core->options.preferences = {
        {"b2_joypad_Left","z"}, {"b2_joypad_Right","x"},
        {"b2_joypad_Up",": *"}, {"b2_joypad_Down","/ ?"},
        {"b2_joypad_B","Space"}, {"b2_joypad_A","Return"},
        {"b2_joypad_Select","Escape"}, {"b2_joypad_Start","Return"}
    };
    _core->corePath=binary.UTF8String; _core->game=game.UTF8String; _core->system=system.UTF8String; _core->save=save.UTF8String;
    NSDictionary *savedOptions = [NSDictionary dictionaryWithContentsOfFile:[self optionsPath]];
    for (NSString *key in savedOptions) {
        NSString *value = savedOptions[key];
        if ([value isKindOfClass:NSString.class]) _core->options.preferences[key.UTF8String] = value.UTF8String;
    }
    _core->handle=dlopen(binary.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
    if(!_core->handle) { _core.reset(); return @"This engine could not be loaded. Install a complete signed build of Light Retro."; }
#define LOAD(field) _core->api.field=reinterpret_cast<decltype(_core->api.field)>(dlsym(_core->handle,"retro_" #field)); if(!_core->api.field) { [self stop]; return @"The bundled game engine is incomplete."; }
    LOAD(init); LOAD(deinit); LOAD(api_version); LOAD(set_environment); LOAD(set_video_refresh); LOAD(set_audio_sample); LOAD(set_audio_sample_batch); LOAD(set_input_poll); LOAD(set_input_state); LOAD(get_system_info); LOAD(get_system_av_info); LOAD(set_controller_port_device); LOAD(load_game); LOAD(unload_game); LOAD(run); LOAD(reset); LOAD(serialize_size); LOAD(serialize); LOAD(unserialize); LOAD(get_memory_data); LOAD(get_memory_size);
#undef LOAD
    if(_core->api.api_version()!=RETRO_API_VERSION) { [self stop]; return @"Unsupported engine API version."; }
    active=_core.get(); frontend=self;
    auto& api=_core->api;
    api.set_environment(environment); api.set_video_refresh(video); api.set_audio_sample(audioSample); api.set_audio_sample_batch(audioBatch); api.set_input_poll(inputPoll); api.set_input_state(inputState);
    api.init(); _core->initialized=true;
    retro_system_info info{}; api.get_system_info(&info);
    retro_game_info content{}; content.path=_core->game.c_str();
    if(!info.need_fullpath) {
        NSError* error=nil; NSData* bytes=[NSData dataWithContentsOfFile:game options:NSDataReadingMappedIfSafe error:&error];
        if(!bytes.length || bytes.length>512*1024*1024) { [self stop]; return @"Could not read this ROM. Download the file locally and try again."; }
        const auto* start=static_cast<const uint8_t*>(bytes.bytes); _core->rom.assign(start,start+bytes.length);
        content.data=_core->rom.data(); content.size=_core->rom.size();
    }
    if(!api.load_game(&content)) { [self stop]; return @"The engine could not open this game. Check its format, matching ROM set, BIOS and companion files."; }
    _core->loaded=true;
    for(unsigned port=0;port<4;port++) api.set_controller_port_device(port,RETRO_DEVICE_JOYPAD);
    retro_system_av_info av{}; api.get_system_av_info(&av);
    [self applyAVInfo:&av];
    if(_core->hardware.context_type!=RETRO_HW_CONTEXT_NONE) {
        if(![_videoView prepareHardwareWidth:av.geometry.max_width height:av.geometry.max_height]) {
            [self stop]; return @"Could not create the N64 graphics surface on this device.";
        }
        [_videoView makeCurrent];
        if(_core->hardware.context_reset) _core->hardware.context_reset();
        _core->hardwareReady=true;
    }
    NSString* ramPath=[save stringByAppendingPathComponent:@"battery.srm"];
    NSData* ram=[NSData dataWithContentsOfFile:ramPath];
    size_t size=api.get_memory_size(RETRO_MEMORY_SAVE_RAM); void* memory=api.get_memory_data(RETRO_MEMORY_SAVE_RAM);
    // mGBA exposes the 128 KiB autodetect buffer until the game first
    // accesses its EEPROM/SRAM. Accept the smaller, actual previous save.
    if (_core->name == "mgba" && size > 128*1024) {
        [self stop]; return @"This cartridge needs a larger save memory than this engine provides.";
    }
    const bool autoSize = _core->name == "mgba" && size == 128*1024 && ram.length < size;
    if (ram.length && memory && (ram.length == size || autoSize)) memcpy(memory,ram.bytes,ram.length);
    if (_core->name == "mgba" && size < 128*1024) {
        const size_t rtcSize = api.get_memory_size(RETRO_MEMORY_RTC);
        if (rtcSize && rtcSize <= 128*1024 - size) {
            NSData *rtc = [NSData dataWithContentsOfFile:[save stringByAppendingPathComponent:@"clock.rtc"]];
            void *clockData = api.get_memory_data(RETRO_MEMORY_RTC);
            if (clockData && rtc.length == rtcSize) memcpy(clockData, rtc.bytes, rtcSize);
        }
    }
    return nil;
}
- (void)configureAudio {
    if (_core->fastForward) return;
    NSError* error=nil;
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault options:0 error:&error];
    [AVAudioSession.sharedInstance setActive:YES error:&error];
    _audioEngine=[[AVAudioEngine alloc] init];
    AVAudioFormat* format=[[AVAudioFormat alloc] initStandardFormatWithSampleRate:_core->sampleRate channels:2];
    auto ring=_core->audio;
    _audioSource=[[AVAudioSourceNode alloc] initWithFormat:format renderBlock:^OSStatus(BOOL* silence,const AudioTimeStamp* time,AVAudioFrameCount count,AudioBufferList* list) {
        if(list->mNumberBuffers==2) ring->pop(static_cast<float*>(list->mBuffers[0].mData),static_cast<float*>(list->mBuffers[1].mData),count);
        else for(unsigned i=0;i<list->mNumberBuffers;i++) memset(list->mBuffers[i].mData,0,list->mBuffers[i].mDataByteSize);
        return noErr;
    }];
    [_audioEngine attachNode:_audioSource]; [_audioEngine connect:_audioSource to:_audioEngine.mainMixerNode format:format];
    [_audioEngine startAndReturnError:&error];
    if(error && self.messageHandler) self.messageHandler(@"Audio is unavailable. Pause and resume after checking your audio device.");
}
- (BOOL)fastForward { return _core && _core->fastForward; }
- (void)setFastForward:(BOOL)enabled {
    if (!_core || !_core->loaded || _core->fastForward == bool(enabled)) return;
    _core->fastForward = enabled;
    if (!_running) return;
    // Discard queued audio only after stopping its real-time consumer.
    [_audioEngine stop]; _audioEngine = nil; _audioSource = nil;
    _core->audio->reset();
    _core->beebAudio = {};
    [self configureAudio];
    _core->audioChanged = false;
}
- (void)start {
    if(!_core || !_core->loaded || _running) return;
    _core->beebAudio = {};
    _core->audio->reset(); [self configureAudio]; _core->audioChanged=false;
    _lastTime=0; _accumulator=0; _running=YES;
    _displayLink=[CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    _displayLink.preferredFrameRateRange=CAFrameRateRangeMake(60,120,60);
    [_displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)tick:(CADisplayLink*)link {
    if(!_core || !_running) return;
    double elapsed=_lastTime?link.timestamp-_lastTime:1.0/_core->fps;
    _lastTime=link.timestamp;
    _accumulator += fmin(elapsed,0.1) * (_core->fastForward ? 2.0 : 1.0);
    double step=1.0/_core->fps;
    int frames=0;
    [_videoView makeCurrent];
    while(_accumulator>=step && frames<4) {
        _core->api.run();
        if (_core->isComputer) _core->computer.finishFrame();
        if (_core->tabFrames && --_core->tabFrames == 0 && _core->computer.callback)
            _core->computer.callback(false, RETROK_TAB, 0, 0);
        for (auto& port : _core->buttons) port.finishFrame();
        _core->hasRun=true; _accumulator-=step; frames++; step=1.0/_core->fps;
    }
    if(frames==4) _accumulator=0;
    if(_core->audioChanged) {
        [_audioEngine stop]; _audioEngine=nil; _audioSource=nil;
        _core->audio->reset(); [self configureAudio]; _core->audioChanged=false;
    }
}
- (void)render:(const void*)data width:(unsigned)width height:(unsigned)height pitch:(size_t)pitch {
    if(!_core || !convertFrame(data,width,height,pitch,_core->pixelFormat,_core->pixels)) return;
    NSData* bytes=[NSData dataWithBytes:_core->pixels.data() length:_core->pixels.size()];
    CGDataProviderRef provider=CGDataProviderCreateWithCFData((__bridge CFDataRef)bytes);
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGImageRef frame=CGImageCreate(width,height,8,32,width*4,space,kCGBitmapByteOrderDefault|kCGImageAlphaLast,provider,nullptr,false,kCGRenderingIntentDefault);
    [self updateDisplayGeometry];
    [_videoView showImage:[UIImage imageWithCGImage:frame]];
    CGImageRelease(frame); CGColorSpaceRelease(space); CGDataProviderRelease(provider);
}
- (void)pause {
    if(_running) [_videoView finish];
    _running=NO; [_displayLink invalidate]; _displayLink=nil;
    [_audioEngine stop]; _audioEngine=nil; _audioSource=nil;
    [self clearButtons];
}
- (BOOL)saveRAM {
    if(!_core || !_core->loaded) return YES;
    auto& api=_core->api; size_t size=api.get_memory_size(RETRO_MEMORY_SAVE_RAM); void* memory=api.get_memory_data(RETRO_MEMORY_SAVE_RAM);
    if (_core->name == "mgba") {
        if (!_core->hasRun) return YES;
        if (size > 128*1024) return NO;
        const size_t rtcSize = api.get_memory_size(RETRO_MEMORY_RTC);
        if (rtcSize) {
            void *clockData = api.get_memory_data(RETRO_MEMORY_RTC);
            if (!clockData || rtcSize > 128*1024 - size) return NO;
            NSData *rtc = [NSData dataWithBytes:clockData length:rtcSize];
            if (![rtc writeToFile:[@(_core->save.c_str()) stringByAppendingPathComponent:@"clock.rtc"]
                          options:NSDataWritingAtomic error:nil]) return NO;
        }
    }
    if(!memory || !size) return YES;
    NSData* data=[NSData dataWithBytes:memory length:size];
    return [data writeToFile:[@(_core->save.c_str()) stringByAppendingPathComponent:@"battery.srm"] options:NSDataWritingAtomic error:nil];
}
- (BOOL)supportsSaveStates {
    // The pinned BBC core advertises a buffer size but cannot save, and
    // returns success when asked to load without restoring the machine.
    return _core && _core->loaded && !_core->isBBC;
}
- (BOOL)prepareStateOperation {
    if(!self.supportsSaveStates) return NO;
    if(UIApplication.sharedApplication.applicationState==UIApplicationStateBackground) return NO;
    [_videoView makeCurrent];
    // Some cores (including N64) finish initialization on their first frame.
    // A saved game may be selected before the display link has ever run.
    if(!_core->hasRun) { _core->api.run(); _core->hasRun=true; }
    return YES;
}
- (BOOL)saveState:(NSString*)path {
    if(![self prepareStateOperation]) return NO;
    size_t size=_core->api.serialize_size(); if(!size || size>128*1024*1024) return NO;
    NSMutableData* bytes=[NSMutableData dataWithLength:size];
    if(!_core->api.serialize(bytes.mutableBytes,size)) return NO;
    if (_core->name == "puae" && _core->disks.count() > 1) {
        const int index = _core->disks.current();
        if (index < 0) return NO;
        const auto tag = _core->disks.stateTag(unsigned(index), _core->game);
        if (tag.empty() || size + tag.size() > 128*1024*1024) return NO;
        [bytes appendBytes:tag.data() length:tag.size()];
    }
    return [bytes writeToFile:path options:NSDataWritingAtomic error:nil];
}
- (BOOL)loadState:(NSString*)path {
    if(![self prepareStateOperation]) return NO;
    NSData* data=[NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
    if (!data.length || data.length > 128*1024*1024) return NO;
    if (_core->name == "puae") {
        const size_t size = _core->api.serialize_size();
        if (!size || data.length < size) return NO;
        if (data.length == size) return _core->api.unserialize(data.bytes,size);
        const auto* tag = static_cast<const uint8_t*>(data.bytes) + size;
        const int index = _core->disks.savedIndex(tag,data.length-size,_core->game);
        const int previous = _core->disks.current();
        if (index < 0 || !_core->disks.select(index)) return NO;
        if (_core->api.unserialize(data.bytes,size) && _core->disks.select(index)) return YES;
        if (previous >= 0) _core->disks.select(previous);
        return NO;
    }
    // VICE includes the mounted drive and mGBA includes detected cartridge
    // save data. Snapshot length can change after initial boot.
    if (_core->name != "vice_x64" && _core->name != "mgba" && data.length != _core->api.serialize_size()) return NO;
    return _core->api.unserialize(data.bytes,data.length);
}
- (NSString*)optionsPath {
    return [@(_core->save.c_str()) stringByAppendingPathComponent:[@(_core->name.c_str()) stringByAppendingString:@"-options.plist"]];
}
- (NSArray<LREmulatorOption *> *)emulatorOptions {
    NSMutableArray *result = [NSMutableArray array];
    if (!_core) return result;
    if (_core->updateDisplay) _core->updateDisplay();
    for (const auto& [key, option] : _core->options.definitions) {
        if (option.visible && !forcedOption(key.c_str()) && option.choices.size() > 1)
            [result addObject:[[LREmulatorOption alloc] initWithKey:key option:option]];
    }
    return result;
}
- (BOOL)setOption:(NSString*)key value:(NSString*)value {
    if (!_core || forcedOption(key.UTF8String) || !_core->options.set(key.UTF8String, value.UTF8String)) return NO;
    NSMutableDictionary *saved = [NSMutableDictionary dictionary];
    for (const auto& [name, selection] : _core->options.preferences) saved[optionString(name)] = optionString(selection);
    if (![saved writeToFile:[self optionsPath] atomically:YES] && self.messageHandler)
        self.messageHandler(@"The setting was applied, but could not be saved for next time.");
    return YES;
}
- (BOOL)toggleMAMEMenu {
    if (!_running || !_core || !_core->computer.callback || _core->name != "mamearcade") return NO;
    if (!_core->tabFrames) _core->computer.callback(true, RETROK_TAB, 0, 0);
    _core->tabFrames = 2;
    return YES;
}
- (void)resetGame { if(_core && _core->loaded) { [_videoView makeCurrent]; _core->api.reset(); } }
- (void)setButton:(NSInteger)button pressed:(BOOL)pressed port:(NSInteger)port {
    if(!_core || port<0 || port>=4 || button<0 || button>=16) return;
    _core->buttons[port].set((unsigned)button, pressed);
}
- (void)setKey:(NSInteger)key pressed:(BOOL)pressed {
    if (_running && _core && _core->isComputer) _core->computer.setKey(key,pressed);
}
- (void)moveMouseX:(NSInteger)dx y:(NSInteger)dy {
    if (_running && _core && _core->isComputer) _core->computer.move(dx,dy);
}
- (void)setMouseButton:(NSInteger)button pressed:(BOOL)pressed {
    if (_running && _core && _core->isComputer) _core->computer.setMouseButton(button,pressed);
}
- (NSArray<NSString *> *)diskLabels {
    NSMutableArray<NSString *> *labels = [NSMutableArray array];
    if (_core && _core->loaded) {
        const auto count = _core->disks.count();
        for (unsigned i = 0; i < count; ++i)
            [labels addObject:optionString(_core->disks.label(i))];
    }
    return [labels copy];
}
- (NSInteger)currentDiskIndex {
    return _core && _core->loaded ? _core->disks.current() : -1;
}
- (BOOL)selectDisk:(NSInteger)index {
    return !_running && _core && _core->loaded && _core->disks.count() > 1 && _core->disks.select(index);
}
- (void)setAxis:(NSInteger)axis value:(float)value stick:(NSInteger)stick port:(NSInteger)port {
    if(_core) _core->analog.set((int)port,(int)stick,(int)axis,value);
}
- (void)clearButtons {
    if (!_core) return;
    if (_core->tabFrames && _core->computer.callback) _core->computer.callback(false, RETROK_TAB, 0, 0);
    _core->computer.clear();
    _core->tabFrames = 0;
    for (auto& port : _core->buttons) port = {};
    _core->analog.clear();
}
- (void)finishGraphics { [_videoView finish]; }
- (void)stop {
    [self pause]; [self saveRAM];
    if(_core) {
        [_videoView makeCurrent];
        if(_core->loaded) _core->api.unload_game();
        if(_core->hardwareReady && _core->hardware.context_destroy) _core->hardware.context_destroy();
        if(_core->initialized) _core->api.deinit();
        if(active==_core.get()) { active=nullptr; frontend=nil; }
        if(_core->handle) dlclose(_core->handle);
        _core.reset();
    }
    [_videoView clear];
    [AVAudioSession.sharedInstance setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}
- (void)dealloc { [self stop]; }
@end
