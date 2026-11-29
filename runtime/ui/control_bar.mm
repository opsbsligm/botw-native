// Touch-first application sidebar. Gameplay mappings and native sensors are unchanged.
#include "imgui.h"
#include "../native_sidebar_ui.h"
#include "../native_amiibo_ui.h"
#include "../native_atmosphere_ui.h"
#include "control_bar.h"
#include "i18n.h"
#include <atomic>
#include <mutex>
#include <string.h>
extern "C" {
#include "../settings.h"
#include "../motion.h"
#include "../framepace.h"
#include "../nvn/output_scale.h"
#include "../nvn/precompile.h"
#include "../nvn/warmup.h"
bool gamelib_legacy_sdk7_profile(void);
void input_reset(void);
void menu_request_window_size_apply(void);
}
static std::atomic<bool> expanded{false};
static std::mutex bounds_lock;
static ImVec2 lower,upper;
bool control_bar_is_open(void) {return expanded.load();}
bool control_bar_hit(float x,float y) {
    std::lock_guard<std::mutex> lock(bounds_lock);
    return x>=lower.x && y>=lower.y && x<upper.x && y<upper.y;
}
void control_bar_toggle(void) {menu_absorb_pad_buttons();expanded=!expanded.load();input_reset();}
void control_bar_draw(float) {
    bool zh=!strncmp(ui_lang(),"zh",2);
    auto t=[zh](const char *en,const char *zhtext){return zh?zhtext:en;};
    static NdSidebar sidebar;bool open=expanded.load(),toggle=false,dirty=false;
    int anchor=g_settings.control_bar_anchor;
    bool content=nd_sidebar_begin(sidebar,open,anchor,t("Breath of the Wild","旷野之息"),zh,&toggle);
    if(content) {
        if(sidebar.page==0) {
            nd_ui_status(t("Live graphics settings","即时画面设置"));
            if(sw_warmup_available()) {
                int st=sw_warmup_state();
                const char *wst;
                if(st==SP_READING) wst=t("Reading the game's shader data...","正在读取游戏着色器数据…");
                else if(st==SP_TRANSLATING) wst=t("Translating shaders...","正在翻译着色器…");
                else if(st==SP_COMPILING) wst=t("Compiling shaders...","正在编译着色器…");
                else if(st==SP_PIPELINES) wst=t("Building render pipelines...","正在构建渲染管线…");
                else if(st==SP_DONE) wst=t("Complete","已完成");
                else if(st==SP_TRANSLATIONS_READY) wst=t("Shader translations ready","着色器翻译已完成");
                else if(st==SP_FAILED) wst=t("Failed","失败");
                else if(st==SP_CANCELLED) wst=t("Stopped","已停止");
                else wst=t("Not started","未开始");
                nd_ui_label(t("Background shader warm-up","背景着色器预热"));
                nd_ui_status(wst, st==SP_FAILED?-1:(st==SP_DONE||st==SP_TRANSLATIONS_READY?1:0));
                if(st==SP_READING||st==SP_COMPILING||st==SP_TRANSLATING||st==SP_PIPELINES)
                    if(ImGui::Button(t("Stop","停止"),ImVec2(-1,44))) sw_warmup_cancel();
            }
            nd_ui_label(t("Frame cap","帧率上限"));
            static const int rates[]={30,40,45,60,90,120,144,0};
            const char *names[]={"30","40","45","60","90","120",t("144 (experimental)","144（实验）"),t("Unlimited","不限帧")};int rate=3;
            for(int i=0;i<8;i++) if(rates[i]==framepace_configured_limit()) rate=i;
            if(nd_ui_choice("##frame-cap",&rate,names,8)) {framepace_set_user_limit(rates[rate]);dirty=true;}
            nd_ui_label(t("Performance overlay","性能浮层"));
            {const char *pn[]={t("Off","关闭"),t("FPS","帧率"),t("Full (CPU / memory / GPU)","完整（CPU / 内存 / GPU）")};
             int po=g_settings.perf_overlay;if(po<0||po>2) po=0;
             if(nd_ui_choice("##perf-overlay",&po,pn,3)) {g_settings.perf_overlay=po;dirty=true;}}
            nd_ui_label(t("Anti-aliasing","抗锯齿"));
            const char *aa[]={t("Off","关闭"),"SMAA","TAA"};
            if(ImGui::BeginCombo("##antialias",aa[std::clamp(rt_antialias(),0,2)])) {
                for(int i=0;i<3;i++) {
                    ImGui::BeginDisabled(!antialias_available(i));
                    if(ImGui::Selectable(aa[i],rt_antialias()==i,0,ImVec2(0,44))) {g_settings.antialias=i;dirty=true;}
                    ImGui::EndDisabled();
                }
                ImGui::EndCombo();
            }
            nd_ui_label(t("Upscaling","画面上采样"));
            const int methods[]={UPSCALE_OFF,UPSCALE_FSR1,UPSCALE_FSR3};
            const char *upscalers[]={t("Native","原始画面"),"AMD FSR 1",t("FSR 3.1 (experimental)","FSR 3.1（实验）")};int current=0;
            for(int i=0;i<3;i++) if(g_settings.upscaler==methods[i]) current=i;
            if(ImGui::BeginCombo("##upscaler",upscalers[current])) {
                for(int i=0;i<3;i++) {
                    bool enabled=upscaler_available(methods[i]);ImGui::BeginDisabled(!enabled);
                    if(ImGui::Selectable(upscalers[i],current==i,0,ImVec2(0,44))) {g_settings.upscaler=methods[i];dirty=true;}
                    ImGui::EndDisabled();
                }
                ImGui::EndCombo();
            }
            nd_ui_label(t("Upscaling quality","上采样质量"));
            const char *quality[]={t("Ultra quality (1.3x)","极致质量（1.3 倍）"),t("Quality (1.5x)","质量（1.5 倍）"),t("Balanced (1.7x)","均衡（1.7 倍）"),t("Performance (2x)","性能（2 倍）"),t("Ultra performance (3x)","极致性能（3 倍）")};
            ImGui::BeginDisabled(g_settings.upscaler==UPSCALE_OFF || !upscale_modes_available());
            dirty|=nd_ui_choice("##quality",&g_settings.upscale_quality,quality,5);ImGui::EndDisabled();
            nd_ui_label(t("Sharpening","锐化强度"));
            ImGui::SliderInt("##sharpness",&g_settings.sharpening,0,10);if(ImGui::IsItemDeactivatedAfterEdit()) dirty=true;
            nd_ui_label(t("Shadow resolution","太阳阴影精度"));
            {static const int shadow[]={SHADOW_CONSOLE,SHADOW_HIGH,SHADOW_ULTRA,SHADOW_EXTREME};static const char *snames[]={t("Console (896)","主机（896）"),t("High (2048)","高（2048）"),t("Ultra (4096)","超高（4096）"),t("Extreme (8192)","极致（8192）")};int si=0;
             for(int i=0;i<4;i++) if(g_settings.shadow_res==shadow[i]) si=i;
             dirty|=nd_ui_choice("##shadow",&si,snames,4);g_settings.shadow_res=shadow[si];}
            nd_ui_label(t("Anisotropic filtering","各向异性过滤"));
            {static const char *anames[]={t("Off (game)","关（游戏自带）"),t("2x","2 倍"),t("4x","4 倍"),t("8x","8 倍"),t("16x","16 倍")};
             dirty|=nd_ui_choice("##aniso",&g_settings.anisotropy,anames,5);}
            nd_ui_label(t("Texture pool warning threshold","贴图池告警阈值"));
            {static const int poolmib[]={0,512,1024,2048,4096,8192};static const char *pn2[]={t("No warning","不提示"),t("512 MiB","512 MiB"),t("1 GiB","1 GiB"),t("2 GiB","2 GiB"),t("4 GiB","4 GiB"),t("8 GiB","8 GiB")};
             int pi=0;for(int i=0;i<6;i++) if(g_settings.tex_pool_mib==poolmib[i]) pi=i;
             if(nd_ui_choice("##texpool",&pi,pn2,6)) {g_settings.tex_pool_mib=poolmib[pi];dirty=true;}
             ImGui::TextWrapped("%s",t("Warns when the game creates a texture pool above this threshold. This does not increase available memory.","游戏创建的贴图池超过此阈值时提示。此设置不会增加可用内存。"));}
            nd_ui_label(t("Field of view","视野范围"));
            ImGui::BeginDisabled(!output_fov_available());
            {static const int fov[]=FOV_CHOICES;static const char *fnames[9];static char fbuf[9][8];
             for(int i=0;i<9;i++){snprintf(fbuf[i],8,"%d%%",fov[i]);fnames[i]=fbuf[i];}
             int fi=3;for(int i=0;i<9;i++) if(g_settings.fov==fov[i]) fi=i;
             dirty|=nd_ui_choice("##fov",&fi,fnames,9);g_settings.fov=fov[fi];}
            ImGui::EndDisabled();
            if(!output_fov_available()) ImGui::TextWrapped("%s",t("Field of view needs validated camera and cutscene support for this game version.","此版本视野调整尚待完成相机与过场验证。"));
            else if(gamelib_legacy_sdk7_profile()) ImGui::TextWrapped("%s",t("Experimental camera test; event framing is connected, cutscenes need device validation.","相机实验：已接入事件状态，过场效果待实机验证。"));
            ImGui::TextWrapped(t("Backend anti-aliasing: %s\nRender scale: %.2fx","后端抗锯齿：%s\n当前渲染比例：%.2f 倍"),aa[std::clamp(rt_antialias(),0,2)],upscale_factor());
            if(ImGui::TreeNode(t("Window size / capabilities","窗口尺寸与能力说明"))) {
                nd_ui_label(t("Window size","窗口尺寸"));
                const int widths[]={960,1280,1280,1920},heights[]={540,720,800,1080};
                const char *sizes[]={"960 x 540","1280 x 720","1280 x 800","1920 x 1080"};int size=2;
                for(int i=0;i<4;i++) if(g_settings.window_w==widths[i] && g_settings.window_h==heights[i]) size=i;
                if(nd_ui_choice("##window-size",&size,sizes,4)) {g_settings.window_w=widths[size];g_settings.window_h=heights[size];menu_request_window_size_apply();dirty=true;}
                ImGui::TextWrapped("%s",t("Fullscreen output follows the display. FSR 4 is unavailable. FSR 3.1 remains behind its experimental backend gate.","全屏输出跟随显示器。FSR 4 不可用，FSR 3.1 仍遵循实验后端门禁。"));ImGui::TreePop();
            }
        } else if(sidebar.page==1) {
            nd_ui_status(motion_has_sensors()?t("Native sensor connected","原生传感器已连接"):t("No motion sensor detected","尚未检测到陀螺仪"),motion_has_sensors()?1:-1);
            nd_ui_label(t("Motion sensitivity","陀螺仪灵敏度"));
            ImGui::SliderFloat("##motion",&g_settings.motion_sens,.1f,3.f,"%.1fx");if(ImGui::IsItemDeactivatedAfterEdit()) dirty=true;
            ImGui::TextWrapped("%s",t("Game bindings stay unchanged. App menus use A to confirm and B to go back.","游戏操作保持原绑定。应用菜单使用 A 确认、B 返回。"));
            nd_ui_label(t("Edge / corner","边框与角落"));
            const char *docks[]={t("Top left","左上"),t("Top","上边"),t("Top right","右上"),t("Right","右边"),t("Bottom right","右下"),t("Bottom","下边"),t("Bottom left","左下"),t("Left","左边")};
            dirty|=nd_ui_choice("##dock",&anchor,docks,8);
            ImGui::TextWrapped("%s",t("Tap the edge handle. Drag the short bar below the title to move.","点击边缘入口展开；拖动标题下方短条移动位置。"));
            if(ImGui::Button(t("More settings","更多设置"),ImVec2(-1,50))) {expanded=false;menu_control_open_full();}
        } else if(sidebar.page==2) nd_draw_amiibo_library("botw-native",zh);
        else nd_draw_atmosphere("botw-native",zh);
    }
    ImVec2 lo,hi;dirty|=nd_sidebar_end(sidebar,open,&anchor,zh,&lo,&hi);
    {std::lock_guard<std::mutex> guard(bounds_lock);lower=lo;upper=hi;}
    g_settings.control_bar_anchor=anchor;
    if(toggle) {control_bar_toggle();dirty=true;}
    if(dirty) settings_save();
}
