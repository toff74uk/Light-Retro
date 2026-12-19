#include "../LightRetro/Emulation/ComputerInput.hpp"
#include "../LightRetro/Emulation/DiskControl.hpp"
#include "../LightRetro/Emulation/BeebAudio.hpp"
#include <cassert>
#include <cstdio>
#include <cstring>
#include <iostream>
#include <vector>

struct KeyEvent { bool down; unsigned key; uint32_t character; uint16_t modifiers; };
static std::vector<KeyEvent> events;
static void onKey(bool down, unsigned code, uint32_t character, uint16_t modifiers) {
    events.push_back({down, code, character, modifiers});
}

static void testInput() {
    ComputerInput input;
    input.callback = onKey;
    input.setKey(-1, true);
    input.setKey(RETROK_LAST, true);
    input.setKey(INT64_MAX, true);
    assert(events.empty() && !input.key(RETROK_LAST));
    input.setKey(RETROK_LSHIFT,true);
    input.setKey(RETROK_a,true);
    input.setKey(RETROK_a,false); // A tap can start and end between frames.
    assert(events.size()==2 && events[1].character=='A' && events[1].modifiers==RETROKMOD_SHIFT);
    assert(input.key(RETROK_a));
    input.finishFrame();
    assert(input.key(RETROK_a));
    input.finishFrame();
    assert(!input.key(RETROK_a) && events.size()==3 && !events.back().down);
    assert(input.key(RETROK_LSHIFT));
    input.setKey(RETROK_LSHIFT,false);
    assert(!input.key(RETROK_LSHIFT) && !events.back().down && !events.back().modifiers);
    input.setKey(RETROK_F11,true);
    input.setKey(RETROK_F11,true);
    assert(events.size()==5);
    input.move(22,-17);
    input.move(-7,5);
    input.setMouseButton(0,true);
    input.setMouseButton(0,false);
    input.setMouseButton(1,true);
    assert(input.mouseState(RETRO_DEVICE_ID_MOUSE_LEFT)==1);
    assert(input.mouseState(RETRO_DEVICE_ID_MOUSE_RIGHT)==1);
    assert(input.mouseState(RETRO_DEVICE_ID_MOUSE_X)==15);
    assert(input.mouseState(RETRO_DEVICE_ID_MOUSE_Y)==-12);
    input.finishFrame();
    assert(!input.mouseState(RETRO_DEVICE_ID_MOUSE_X));
    input.move(INT64_MAX,INT64_MIN);
    input.move(INT64_MAX,INT64_MIN);
    assert(input.mouseState(RETRO_DEVICE_ID_MOUSE_X)==INT16_MAX);
    assert(input.mouseState(RETRO_DEVICE_ID_MOUSE_Y)==INT16_MIN);
    input.finishFrame();
    assert(!input.mouseState(RETRO_DEVICE_ID_MOUSE_LEFT) && input.mouseState(RETRO_DEVICE_ID_MOUSE_RIGHT));
    input.clear();
    assert(events.size()==6 && events.back().key==RETROK_F11 && !events.back().down);
    assert(!input.key(RETROK_F11) && !input.mouseState(RETRO_DEVICE_ID_MOUSE_RIGHT));
    input.finishFrame();
    assert(events.size()==6);
    assert(ComputerInput::bbcAxis(0,0,1u << RETRO_DEVICE_ID_JOYPAD_LEFT)==-32767);
    assert(ComputerInput::bbcAxis(1,0,1u << RETRO_DEVICE_ID_JOYPAD_DOWN)==32767);
    assert(ComputerInput::bbcAxis(1,1234,1u << RETRO_DEVICE_ID_JOYPAD_UP)==1234);
}

static bool ejected=false, failInsert=false, failClose=false;
static unsigned disk=0, disks=3;
static bool setEject(bool value) {
    if (!value && failClose) { failClose=false; return false; }
    ejected=value;
    return true;
}
static bool insert(unsigned value) {
    assert(ejected);
    if (failInsert) { failInsert=false; return false; }
    disk=value;
    return true;
}
static void testDisks() {
    DiskControl drive;
    assert(!drive.count() && !drive.select(0));
    retro_disk_control_callback legacy{};
    assert(!drive.install(&legacy));
    legacy.get_num_images=[](){return disks;};
    legacy.get_image_index=[](){return disk;};
    legacy.get_eject_state=[](){return ejected;};
    legacy.set_eject_state=setEject;
    legacy.set_image_index=insert;
    assert(drive.install(&legacy));
    assert(drive.count()==3 && drive.current()==0);
    assert(drive.label(1)=="Disk 2" && drive.label(3).empty());
    assert(!drive.select(-1) && !drive.select(3) && !drive.select(INT64_MAX));
    assert(drive.select(1) && drive.current()==1 && !ejected);
    failInsert=true;
    assert(!drive.select(2) && drive.current()==1 && !ejected);
    failClose=true;
    assert(!drive.select(2) && drive.current()==1 && !ejected);
    ejected=true;
    assert(drive.current()==-1 && drive.select(2) && drive.current()==2 && !ejected);
    disks=1000000;
    assert(!drive.count() && !drive.select(3));
    disks=3;
    retro_disk_control_ext_callback ext{};
    ext.get_num_images=legacy.get_num_images;
    ext.get_image_index=legacy.get_image_index;
    ext.get_eject_state=legacy.get_eject_state;
    ext.set_eject_state=setEject;
    ext.set_image_index=insert;
    ext.get_image_label=[](unsigned i, char* s, size_t n) {
        if (!i) return false;
        if (i==2) std::memset(s,'x',n); // Older cores may omit the terminator.
        else std::snprintf(s,n,"Levels");
        return true;
    };
    ext.get_image_path=[](unsigned, char* s, size_t n) {
        std::snprintf(s,n,"/private/folder/Game.adf");
        return true;
    };
    assert(drive.install(&ext));
    ext={}; // Caller can release its table after registration.
    assert(drive.label(0)=="Disk 1 · Game.adf");
    assert(drive.label(1)=="Disk 2 · Levels");
    assert(drive.label(2).size() < 1050);
    assert(drive.select(0) && drive.current()==0);
    const auto tag = drive.stateTag(1,"/private/folder/set.m3u");
    assert(tag.find("/private/")==std::string::npos);
    const auto* bytes = reinterpret_cast<const uint8_t*>(tag.data());
    assert(drive.savedIndex(bytes,tag.size(),"/private/folder/set.m3u")==1);
    assert(drive.savedIndex(bytes,tag.size()-1,"/private/folder/set.m3u")==-1);
    assert(drive.savedIndex(bytes,2,"set.m3u")==-1);
    disks = 2;
    assert(drive.savedIndex(bytes,tag.size(),"set.m3u")==-1);
    disks = 3;
    ext.get_num_images = legacy.get_num_images;
    ext.get_image_index = legacy.get_image_index;
    ext.get_eject_state = legacy.get_eject_state;
    ext.set_eject_state = setEject;
    ext.set_image_index = insert;
    ext.get_image_label=[](unsigned, char* s, size_t n) {
        std::snprintf(s,n,"Levels");
        return true;
    };
    ext.get_image_path=[](unsigned, char* s, size_t n) {
        std::snprintf(s,n,"/private/folder/Replaced.adf");
        return true;
    };
    assert(drive.install(&ext));
    assert(drive.savedIndex(bytes,tag.size(),"/private/folder/set.m3u")==-1);
}

static void testAudio() {
    BeebAudio filter;
    AudioRing ring;
    int16_t data[5000*2];
    for (unsigned i=0; i<5000; ++i) {
        data[2*i]=16384;
        data[2*i+1]=-32768;
    }
    filter.push(ring,data,2);
    filter.push(ring,data+4,4998);
    float left[1001],right[1001];
    ring.pop(left,right,1001);
    for (unsigned i=2; i<1000; ++i)
        assert(left[i]==0.5f && right[i]==-1.0f);
    assert(!left[1000] && !right[1000]);
}

int main() {
    testInput();
    testDisks();
    testAudio();
    std::cout << "Computer keyboard, mouse, disk swap and BBC audio tests passed\n";
}
