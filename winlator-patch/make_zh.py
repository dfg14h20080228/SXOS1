# -*- coding: utf-8 -*-
import re, html, os

ZH = {
"a_network_error_occurred":"网络出错了",
"about":"关于","active_windows":"活动窗口","add":"添加","add_to_favorites":"加入收藏",
"adrenotools_driver":"Adrenotools 驱动","advanced":"高级","async_pipeline_creation":"异步管线创建",
"audio":"音频","audio_driver":"音频驱动","auto":"自动","average_latency":"平均延迟",
"background":"背景","battery":"电池","binding":"按键","binding_down":"按键 · 下","binding_left":"按键 · 左",
"binding_right":"按键 · 右","binding_up":"按键 · 上","bindings":"按键设置","both":"两者",
"box64":"Box64","box64_logs":"Box64 日志","box64_preset":"Box64 预设","box64_version":"Box64 版本",
"brightness":"亮度","bring_to_front":"置于最前","browse":"浏览","builtin_wine":"内置（Wine）",
"cache":"缓存","cancel":"取消","capacity":"容量","capture_pointer_on_external_mouse":"外接鼠标时捕获指针",
"channel":"通道","chip_text":"芯片型号","clear_cache":"清空缓存","clear_text_end_icon_content_description":"清除文字",
"color":"颜色","color_adjustment":"色彩调整","columns":"列数","configuration":"配置",
"conservative":"保守","container":"容器","containers":"容器","contains":"包含",
"contrast":"对比度","controls_editor":"按键编辑器","controls_profile":"按键方案","copy":"复制",
"copying_files":"正在复制文件…","creating_container":"正在创建容器…","credits_and_third_party_apps":"致谢与第三方应用",
"current":"当前","cursor_size":"光标大小","cursor_speed":"光标速度","custom":"自定义",
"custom_device":"自定义设备","custom_text":"自定义文字","cut":"剪切","d3d_feature_level":"D3D 功能级别",
"dark":"深色","ddraw_wrapper":"DDraw 封装","default_no_override":"默认（不覆盖）","desktop":"桌面",
"direct3d":"Direct3D","directinput":"DirectInput","directinput_mapper_type":"DirectInput 映射类型",
"directmusic":"DirectMusic","directplay":"DirectPlay","directshow":"DirectShow","directsound":"DirectSound",
"directx":"DirectX","disable":"关闭","disable_mouse_input":"禁用鼠标输入","disable_vertex_array_bgra":"禁用 vertex array BGRA",
"disabled":"已禁用",
"do_you_want_to_download_the_selected_profiles":"要下载选中的方案吗？",
"do_you_want_to_duplicate_this_container":"要复制这个容器吗？",
"do_you_want_to_duplicate_this_preset":"要复制这个预设吗？",
"do_you_want_to_duplicate_this_profile":"要复制这个方案吗？",
"do_you_want_to_end_this_process":"要结束这个进程吗？",
"do_you_want_to_reinstall_system_files":"要重装系统文件吗？",
"do_you_want_to_remove_this_component_version":"要删除这个组件版本吗？",
"do_you_want_to_remove_this_container":"要删除这个容器吗？",
"do_you_want_to_remove_this_controller":"要删除这个手柄吗？",
"do_you_want_to_remove_this_file":"要删除这个文件吗？",
"do_you_want_to_remove_this_preset":"要删除这个预设吗？",
"do_you_want_to_remove_this_profile":"要删除这个方案吗？",
"do_you_want_to_remove_this_wine_version":"要删除这个 Wine 版本吗？",
"do_you_want_to_reset_configurations":"要重置配置吗？",
"documents":"文档","download_file":"下载文件","downloading_file":"正在下载文件…","downloads":"下载",
"dpi_font_size":"DPI（字体大小）","drive":"盘符","drive_c":"C: 盘","drives":"盘符","duplicate":"复制一份",
"duplicating_container":"正在复制容器…","dxwrapper":"DX 封装",
"dxwrapper_help_content":"<i><b>WineD3D</b></i>：把 DirectX 1~11 翻译成 OpenGL。<br /><br />"
  "<i><b>DXVK</b></i>：把 Direct3D 9~11 翻译成 Vulkan，速度更快，适合游戏。<br /><br />"
  "<i><b>VKD3D</b></i>：把 Direct3D 12 翻译成 Vulkan。<br /><br />"
  "<i><b>CNC DDraw</b></i>：老游戏专用的 DirectDraw 实现，兼容性更好。",
"edit":"编辑","edit_container":"编辑容器","enable":"开启",
"enable_background_protection":"开启后台保护",
"enable_background_protection_tooltip":"锁屏或切到后台时保持容器存活，但里面的进程会暂停。",
"enable_background_wakelock":"锁屏时保持唤醒",
"enable_background_wakelock_tooltip":"避免解锁返回时出现问题。",
"enable_crt_shader":"开启 CRT 滤镜","enable_csmt":"开启 CSMT（命令流多线程）",
"enable_direct_rendering":"开启直接渲染","enable_fxaa":"开启 FXAA",
"enable_strict_shader_math":"开启严格着色器计算","enable_vibration":"开启振动",
"enable_wine_debug":"开启 Wine 调试","enabled":"已启用","end_process":"结束进程",
"environment_variables":"环境变量","estimated_used_space":"预计占用空间","exec_arguments":"启动参数",
"exit":"退出","export":"导出","export_profile":"导出方案","exposed_dropdown_menu_content_description":"显示下拉菜单",
"exposed_extensions":"开放的扩展","external_controller":"外接手柄","external_controllers":"外接手柄",
"favorites":"收藏",
"fgs_notification_channel_desc":"让 Winlator 在后台保持运行，避免 Wine 会话被安卓系统清理掉。",
"fgs_notification_content_container_background":"有容器在后台运行",
"fgs_notification_content_container_foreground":"有容器正在运行",
"fgs_notification_content_else":"Winlator 正在后台运行",
"file":"文件","file_added_to_favorites":"已加入收藏","file_location":"文件位置","file_manager":"文件管理器",
"finishing_installation":"正在完成安装…","folder":"文件夹","force":"强制","force_fullscreen":"强制全屏",
"frame_rate":"帧率","full":"完整","game_controllers":"游戏手柄","gamepad":"手柄","gamepad_model":"手柄型号",
"gamma":"伽马","general":"常规","gpu_name":"GPU 名称","graphics_driver":"显卡驱动","height":"高度",
"home":"主目录","horizontal":"横向","hud_mode":"HUD 模式","icon":"图标","icon_content_description":"对话框图标",
"image":"图片","image_cache_size":"图片缓存大小","import_profile":"导入方案","information":"信息",
"input_controls":"输入控制","install_component":"安装组件","install_wine":"安装 Wine",
"installed_version":"已安装版本","installing_system_files":"正在安装系统文件…","instrument":"乐器",
"intermediate":"中级","internal_storage":"内部存储","items":"项","keyboard":"键盘","language":"语言",
"letter":"字母","light":"浅色","loading":"正在加载…","location":"位置","locations":"位置","logs":"日志",
"logs_exported_to":"日志已导出到","low_latency":"低延迟","magnifier":"放大镜",
"max_device_memory":"最大设备内存","memory":"内存","midi_input_device":"MIDI 输入设备",
"midi_soundfont":"MIDI 音色库","minimal":"最小","mode":"模式","modified":"修改时间","mouse":"鼠标",
"mouse_warp_override":"鼠标跳转覆盖","move_cursor_to_touchpoint":"光标跟随触点",
"move_mouse_when_pressed":"按下时移动鼠标",
"multiselection_combobox_display_text":"已选 %1$d 项，共 %2$d 项",
"name":"名称","native_resolution":"原生分辨率","native_windows":"原生（Windows）",
"new_container":"新建容器","new_environment_variable":"新建环境变量","new_folder":"新建文件夹","new_task":"新任务",
"no_control_element_selected":"没有选中控件","no_items_to_display":"没有可显示的项目",
"no_profile_found":"没找到方案","no_profile_selected":"没有选中方案","none":"无","not_set":"未设置",
"note":"备注","offscreen_rendering_mode":"离屏渲染模式","ok":"确定","opacity":"不透明度",
"open_android_browser_from_wine":"从 Wine 打开安卓浏览器","open_directory":"打开目录","open_file":"打开文件",
"opengl_version":"OpenGL 版本","options":"选项","orientation":"方向","overlay_opacity":"叠加层不透明度",
"performance":"性能","performance_mode":"性能模式","pid":"进程号","pip_mode":"画中画模式","player":"播放器",
"power_saving":"省电","preparing_installation":"正在准备安装…","present_mode":"呈现模式","preset":"预设",
"press_any_button_on_your_controller":"请按下手柄上的任意键","process_name":"进程名","processes":"进程",
"processor_affinity":"处理器亲和性","processor_affinity_32_bit_apps":"处理器亲和性（32 位程序）",
"profile":"方案","profile_exported_to":"方案已导出到","profile_name":"方案名称","range":"范围",
"reinstall_system_files":"重装系统文件","relative_mouse_movement":"相对鼠标移动","remove":"移除",
"removing_container":"正在删除容器…","removing_files":"正在删除文件…","removing_wine":"正在删除 Wine…",
"rename":"重命名","renderer":"渲染器","reset":"重置","resource_memory_type":"资源内存类型","run":"运行",
"save_logs_to_file":"保存日志到文件","save_mem_on_run_from_steam":"从 Steam 启动时节省内存",
"scale":"缩放","screen_effect":"屏幕特效","screen_size":"屏幕分辨率","select_profile":"选择方案",
"settings":"设置","shape":"形状","shortcuts":"快捷方式","show_desktop":"显示桌面",
"show_touchscreen_controls":"显示触屏按键","simple_fps":"简易（帧率）","size":"大小","solid_color":"纯色",
"sound":"声音","stability":"稳定性","starting_up":"正在启动…","startup_selection":"启动服务",
"startup_selection_aggressive":"激进（只加载最少服务）",
"startup_selection_essential":"精简（只加载必要服务）",
"startup_selection_normal":"正常（加载全部服务）",
"storage_info":"存储信息","system":"系统","system_font":"系统字体","target_path":"目标路径",
"task_manager":"任务管理器",
"the_settings_have_been_changed_do_you_want_to_restart_the_app":"设置已修改，要重启应用吗？",
"theme":"主题","there_already_file_with_that_name":"已有同名文件",
"there_are_no_items_to_download":"没有可下载的项目","toggle_fullscreen":"切换全屏","toggle_switch":"开关",
"total":"总计","touchpad_help":"触控板说明",
"touchpad_help_main_menu_description":"四指轻点","touchpad_help_main_menu_title":"主菜单",
"touchpad_help_mouse_left_click_description":"单指短点","touchpad_help_mouse_left_click_title":"鼠标左键",
"touchpad_help_mouse_right_click_description":"一指按住，另一指短点","touchpad_help_mouse_right_click_title":"鼠标右键",
"touchpad_help_mouse_scroll_wheel_description":"两指轻点后移动","touchpad_help_mouse_scroll_wheel_title":"鼠标滚轮",
"trace":"跟踪","type":"类型","unable_to_download_file":"下载文件失败",
"unable_to_import_profile":"导入方案失败","unable_to_install_system_files":"安装系统文件失败",
"unable_to_install_wine":"安装 Wine 失败","unable_to_remove_this_wine_version":"删除这个 Wine 版本失败",
"untitled":"未命名","updating_system_files":"正在更新系统文件…",
"use_android_clipboard_on_Wine":"在 Wine 里使用安卓剪贴板",
"v7_preference_off":"关","v7_preference_on":"开","value":"值",
"vcrun2005":"Visual C++ 2005","vcrun2010":"Visual C++ 2010","version":"版本",
"vertical":"纵向","video_memory_size":"显存大小","view_style":"视图样式","voltage":"电压","volume":"音量",
"vulkan_version":"Vulkan 版本","width":"宽度","win_components":"Windows 组件",
"windows_version":"Windows 版本","wine_configuration":"Wine 配置","wine_debug_channel":"Wine 调试通道",
"wine_version":"Wine 版本","wmdecoder":"Windows 媒体解码器","xaudio":"XAudio",
"you_cannot_paste_files_here":"这里不能粘贴文件",
"you_cannot_remove_this_component_version":"这个组件版本不能删除",
"you_cannot_remove_this_preset":"这个预设不能删除","zero_no_limit":"0（不限制）",
# Box64 帮助文本（保留 <b>/<br /> 标签）
"box64_env_var_help__dynarec_bigblock":"<b>动态翻译的代码块大小</b><br /><br /> <b>0</b>：不追求把块做大（最稳）<br /> <b>1</b>：尽量把块做大<br /> <b>2</b>：块更大（重叠时继续，仅限 elf 内存）<br /> <b>3</b>：块更大（重叠时继续，所有类型内存）",
"box64_env_var_help__dynarec_callret":"<b>CALL/RET 指令的优化</b><br /><br /> <b>0</b>：不优化，走跳转表<br /> <b>1</b>：尽量优化，能跳过跳转表就跳<br /> <b>2</b>：同上，并处理返回被改写过的代码块<br /> <b>3</b>：同 2，并跟踪代码块占用（更慢、更稳）",
"box64_env_var_help__dynarec_fastnan":"按 x86 方式生成 -NAN",
"box64_env_var_help__dynarec_fastround":"<b>浮点取整精度</b><br /><br /> <b>0</b>：完全按 x86 方式<br /> <b>1</b>：不做特殊处理，最快<br /> <b>2</b>：在 1 的基础上再加速 double→float",
"box64_env_var_help__dynarec_forward":"构建代码块时允许的最大前向跳转值",
"box64_env_var_help__dynarec_nativeflags":"尽量使用本机标志位（更快）",
"box64_env_var_help__dynarec_safeflags":"<b>CALL/RET 的标志位处理</b><br /><br /> <b>0</b>：当作不需要标志位（最快，可能不稳）<br /> <b>1</b>：多数 RET 需要，多数 CALL 不需要<br /> <b>2</b>：全部需要（最慢，最稳）",
"box64_env_var_help__dynarec_strongmem":"<b>强内存模型模拟</b><br /><br /> <b>0</b>：不做特殊处理<br /> <b>1</b>：写内存时加部分内存屏障<br /> <b>2</b>：1 的全部，且每次写内存都加<br /> <b>3</b>：2 的全部，读内存和部分 SSE 指令也加",
"box64_env_var_help__dynarec_wait":"是否等待代码块填充完成再执行",
"box64_env_var_help__dynarec_weakbarrier":"<b>弱化内存屏障以提速</b><br /><br /> <b>0</b>：常规安全屏障<br /> <b>1</b>：用弱屏障换性能<br /> <b>2</b>：1 的全部，并取消最后的写屏障",
"box64_env_var_help__dynarec_x87double":"x87 浮点用 Float/Double 模拟",
}

SRC='res/values/strings.xml'
DST='res/values-zh-rCN/strings.xml'

def parse(path):
    s=open(path,encoding='utf-8').read()
    return re.findall(r'<string name="([^"]+)"([^>]*)>(.*?)</string>', s, re.S)

cur=dict((n,(a,v)) for n,a,v in parse(DST))
base=parse(SRC)
out={}
added=0
for n,a,v in base:
    if n in cur:
        out[n]=cur[n]
    elif n in ZH:
        val=v
        # 校验占位符没丢
        ph=set(re.findall(r'%\d*\$?[sd]', html.unescape(v)))
        if ph and not ph.issubset(set(re.findall(r'%\d*\$?[sd]', ZH[n]))):
            out[n]=(a,v)
            continue
        out[n]=(a, ZH[n]); added+=1
    else:
        out[n]=(a,v)
xml=['<?xml version="1.0" encoding="utf-8"?>','<resources>']
for n,(a,v) in sorted(out.items()):
    xml.append('    <string name="%s"%s>%s</string>'%(n,a,v))
xml.append('</resources>')
open(DST,'w',encoding='utf-8').write('\n'.join(xml)+'\n')
print('原有中文', len(cur), '｜本次新增', added, '｜总计条目', len(out))
