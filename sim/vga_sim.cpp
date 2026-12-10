// Verilator harness: runs the Tiny Tapeout VGA design and writes frames as PPM files.
// Usage: vga_sim <frames> <every_nth> <out_dir>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <string>
#include <vector>
#include "Vtop.h"
#include "verilated.h"

static const int H_TOTAL = 800, V_TOTAL = 525, H_DISPLAY = 640, V_DISPLAY = 480;

int main(int argc, char** argv) {
    const int frames = argc > 1 ? atoi(argv[1]) : 108;
    const int every  = argc > 2 ? atoi(argv[2]) : 2;
    const std::string out = argc > 3 ? argv[3] : "frames";

    Verilated::commandArgs(argc, argv);
    Vtop* top = new Vtop;
    top->ena = 1; top->ui_in = 0; top->uio_in = 0;

    auto tick = [&]() { top->clk = 0; top->eval(); top->clk = 1; top->eval(); };

    // Reset for 10 clocks
    top->rst_n = 0;
    for (int i = 0; i < 10; i++) tick();
    top->rst_n = 1;
    top->clk = 0; top->eval();

    // The design has a pipeline register and registered outputs, so the outputs
    // come 2 clocks after the pixel position. Advance 2 clocks, so that each
    // sample below shows the pixel at x, y.
    for (int i = 0; i < 2; i++) {
        tick();
        top->clk = 0; top->eval();
    }

    // After reset the sync generator starts at x = 0, y = 0.
    // The outputs before each rising edge show the current pixel.
    std::vector<uint8_t> img(H_DISPLAY * V_DISPLAY * 3);
    for (int f = 0; f < frames; f++) {
        const bool keep = (f % every) == 0;
        for (int y = 0; y < V_TOTAL; y++) {
            for (int x = 0; x < H_TOTAL; x++) {
                if (keep && x < H_DISPLAY && y < V_DISPLAY) {
                    const uint8_t u = top->uo_out;  // {hsync, B0, G0, R0, vsync, B1, G1, R1}
                    const int r = ((u >> 0) & 1) * 2 + ((u >> 4) & 1);
                    const int g = ((u >> 1) & 1) * 2 + ((u >> 5) & 1);
                    const int b = ((u >> 2) & 1) * 2 + ((u >> 6) & 1);
                    uint8_t* p = &img[(y * H_DISPLAY + x) * 3];
                    p[0] = r * 85; p[1] = g * 85; p[2] = b * 85;
                }
                tick();
                top->clk = 0; top->eval();
            }
        }
        if (keep) {
            char name[512];
            snprintf(name, sizeof name, "%s/frame%04d.ppm", out.c_str(), f);
            FILE* fp = fopen(name, "wb");
            if (!fp) { perror(name); return 1; }
            fprintf(fp, "P6\n%d %d\n255\n", H_DISPLAY, V_DISPLAY);
            fwrite(img.data(), 1, img.size(), fp);
            fclose(fp);
        }
    }
    delete top;
    return 0;
}
