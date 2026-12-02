#version 300 es
precision mediump float;

in vec2 v_texcoord;
uniform sampler2D tex;
layout(location = 0) out vec4 fragColor;

void main() {
    vec4 pix = texture(tex, v_texcoord);
    // Warm ~3800K blue-light reduction filter
    fragColor = vec4(pix.r, pix.g * 0.87, pix.b * 0.68, pix.a);
}
