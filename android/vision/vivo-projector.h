// MiniCPM-V 4.7 1B uses BF16 vision weights. On the Dimensity 9400, pack
// the linear layers for Arm's I8MM kernels while the projector is loading.
#pragma once

#include "mtmd-model.h"
#include <sys/system_properties.h>
#include <sys/auxv.h>
#include <asm/hwcap.h>
#include <algorithm>
#include <cstring>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace vivo_projector {
inline bool supported() {
    char model[PROP_VALUE_MAX] = {}, soc[PROP_VALUE_MAX] = {};
    __system_property_get("ro.product.model", model);
    __system_property_get("ro.soc.model", soc);
    return strcmp(model, "V2405A") == 0 && strcmp(soc, "MT6991") == 0 &&
           (getauxval(AT_HWCAP2) & HWCAP2_I8MM);
}

inline ggml_backend_buffer_type_t buffer_type(const mtmd_model & model, ggml_context * metadata, ggml_backend_buffer_type_t base) {
    auto cpu = ggml_backend_dev_by_type(GGML_BACKEND_DEVICE_TYPE_CPU);
    if (!supported() || model.proj_type != PROJECTOR_TYPE_MINICPMV4_7 ||
        model.hparams.n_ff != 4304 || !cpu || base != ggml_backend_dev_buffer_type(cpu)) return nullptr;
    // Confirm the downloaded projector uses the BF16/4304 layout before
    // padding channels. Already-quantized or differently shaped models use mtmd as shipped.
    for (int i = 0; i < model.hparams.n_layer; ++i) {
        const auto prefix = "v.blk." + std::to_string(i);
        auto up = ggml_get_tensor(metadata, (prefix + ".ffn_up.weight").c_str());
        auto down = ggml_get_tensor(metadata, (prefix + ".ffn_down.weight").c_str());
        auto bias = ggml_get_tensor(metadata, (prefix + ".ffn_up.bias").c_str());
        if (!up || !down || !bias || up->type != GGML_TYPE_BF16 || down->type != GGML_TYPE_BF16 ||
            up->ne[1] != 4304 || down->ne[0] != 4304 || bias->ne[0] != 4304) return nullptr;
    }
    auto extra = reinterpret_cast<ggml_backend_dev_get_extra_bufts_t>(
        ggml_backend_reg_get_proc_address(ggml_backend_dev_backend_reg(cpu), "ggml_backend_dev_get_extra_bufts"));
    if (extra) {
        for (auto buffers = extra(cpu); *buffers; ++buffers) {
            if (strcmp(ggml_backend_buft_name(*buffers), "CPU_KLEIDIAI") == 0) return *buffers;
        }
    }
    return nullptr;
}

inline bool ends_with(const ggml_tensor * t, const char * suffix) {
    size_t n = strlen(t->name), m = strlen(suffix);
    return n >= m && strcmp(t->name + n - m, suffix) == 0;
}

inline ggml_tensor * make_tensor(const ggml_tensor * src, ggml_context * regular, ggml_context * packed) {
    if (packed && src->type == GGML_TYPE_BF16 && ggml_n_dims(src) == 2) {
        // Pad the hidden FFN channels in both adjacent matrices and the bias.
        // Their zero activation leaves the projected output unchanged.
        auto k = src->ne[0], n = src->ne[1];
        if (k == 4304 && ends_with(src, ".ffn_down.weight")) k = 4320;
        if (n == 4304 && ends_with(src, ".ffn_up.weight")) n = 4320;
        if (k % 32 == 0) return ggml_new_tensor_2d(packed, GGML_TYPE_Q8_0, k, n);
    }
    if (packed && src->ne[0] == 4304 && ends_with(src, ".ffn_up.bias"))
        return ggml_new_tensor_1d(regular, src->type, 4320);
    return ggml_dup_tensor(regular, src);
}

inline void read_weights(std::istream & input, const ggml_tensor * src, ggml_tensor * dst) {
    // Convert a few rows at a time so peak scratch space is bounded even for the merger.
    constexpr int rows_per_chunk = 32;
    const int64_t k = src->ne[0], n = src->ne[1], stride = dst->ne[0];
    std::vector<ggml_bf16_t> raw(rows_per_chunk * k);
    std::vector<float> values(rows_per_chunk * stride, 0);
    std::vector<uint8_t> quantized(ggml_nbytes(dst));
    const auto row_bytes = ggml_row_size(GGML_TYPE_Q8_0, stride);
    for (int64_t row = 0; row < dst->ne[1]; row += rows_per_chunk) {
        const int64_t rows = std::min<int64_t>(rows_per_chunk, dst->ne[1] - row);
        const int64_t read_rows = std::clamp<int64_t>(n - row, 0, rows);
        if (read_rows && !input.read(reinterpret_cast<char *>(raw.data()), read_rows * k * sizeof(ggml_bf16_t)))
            throw std::runtime_error("Truncated BF16 projector weights");
        if (stride == k) {
            ggml_bf16_to_fp32_row(raw.data(), values.data(), read_rows * k);
        } else {
            for (int64_t i = 0; i < read_rows; ++i)
                ggml_bf16_to_fp32_row(raw.data() + i * k, values.data() + i * stride, k);
        }
        std::fill(values.begin() + read_rows * stride, values.begin() + rows * stride, 0.f);
        ggml_quantize_chunk(GGML_TYPE_Q8_0, values.data(), quantized.data() + row * row_bytes, 0, rows, stride, nullptr);
    }
    ggml_backend_tensor_set(dst, quantized.data(), 0, quantized.size());
}
} // namespace vivo_projector
