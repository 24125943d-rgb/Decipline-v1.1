shader_type canvas_item;
render_mode blend_add;

void fragment() {
    vec2 uv = UV;
    // 居中坐标
    vec2 p = uv - 0.5;
    
    // 旋转 45 度，从左下贯穿到右上
    float angle = 0.785; // 45度
    float cosA = cos(angle);
    float sinA = sin(angle);
    vec2 rotated_p = vec2(
        p.x * cosA - p.y * sinA,
        p.x * sinA + p.y * cosA
    );
    
    // axis 是沿着螺旋前进的方向
    float axis = rotated_p.x;
    
    // 螺旋参数
    float frequency = 12.0; // 螺旋的密集度
    float amplitude = 0.12; // 螺旋的半径（宽度）
    
    // 两个点在 3D 圆周上的角度
    float phase1 = axis * frequency + TIME * 0.8;
float phase2 = axis * frequency + 3.14159 + TIME * 0.8;
    
    // 3D 投影
    float y1 = sin(phase1) * amplitude;
    float z1 = cos(phase1); 
    
    float y2 = sin(phase2) * amplitude;
    float z2 = cos(phase2);
    
    // 当前像素的垂直位置
    float py = rotated_p.y;
    
    // 线的粗细
    float width1 = 0.002 + (z1 + 1.0) * 0.0015;
    float width2 = 0.002 + (z2 + 1.0) * 0.0015;
    
    float dist1 = abs(py - y1);
    float dist2 = abs(py - y2);
    
    // 画线
    float line1 = smoothstep(width1, 0.0, dist1);
    float line2 = smoothstep(width2, 0.0, dist2);
    
    // 亮度衰减：转到背面的线（Z 为负）变暗
    line1 *= (z1 * 0.5 + 0.5);
    line2 *= (z2 * 0.5 + 0.5);
    
    // 画横杠
    float rung = 0.0;
    if (dist1 < 0.01 && dist2 < 0.01) {
        rung = step(0.8, sin(axis * 100.0)); 
    }
    
    // 组合颜色（青色）
    vec4 line_color = vec4(0.1, 0.89, 0.9, 1.0);
    
    // 去掉了 fade 渐隐，直接控制最终透明度
    // 这里的 0.15 是整体透明度，如果还觉得亮，可以改成 0.1 或 0.08
    float alpha = (line1 + line2 + rung * 0.5) * 0.15; 
    
    COLOR = vec4(line_color.rgb, alpha);
}