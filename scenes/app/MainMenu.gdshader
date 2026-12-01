shader_type canvas_item;

void fragment() {
    // 【网格大小】你想让格子多大就改这里
    float grid_size = 100.0; 
    
    // 【居中计算】让网格以屏幕中心为原点
    vec2 center = SCREEN_PIXEL_SIZE * vec2(0.5, 0.5) * 1000000.0; // 获取屏幕中心
    vec2 pos = (FRAGCOORD.xy - center) / grid_size;
    
    // 获取当前像素在格子里的位置 (0.0 到 1.0)
    vec2 grid = abs(fract(pos) - 0.5);
    
    // 【线条粗细】越小线越细
    float line_width = 0.009;
    
    // 如果靠近网格线，就画颜色
    if (grid.x < line_width || grid.y < line_width) {
        // 【透明度】0.05 是微亮，0.02 是很暗，0.1 是明显
        COLOR = vec4(0.1, 0.89, 0.9, 0.05); 
    } else {
        // 中间完全透明
        COLOR = vec4(0.0, 0.0, 0.0, 0.0); 
    }
}