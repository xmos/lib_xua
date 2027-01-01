// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/*
 * Stream format descriptor tests. Built with three input and three output
 * formats of different subslot sizes and resolutions (see CMakeLists.txt).
 * Walks the UAC2
 * configuration descriptor and checks that the Format Type I descriptor of
 * every streaming alternate setting advertises the subslot size and
 * resolution that Endpoint 0 configures for it (g_subSlot_*_HS and
 * g_sampRes_*_HS), which is the format the device then sends or expects.
 */
#include "xua_unit_tests.h"
#include "xua.h"

/* The UAC2 configuration descriptor, cfgDesc_Audio2 in xua_ep0_descriptors.h
 * (included by xua_endpoint0.c). Its type is private to that file, and the
 * linker checks symbol types, so take its address directly. */
static const unsigned char *config_descriptor(void)
{
    const unsigned char *d;
    asm("ldaw %0, dp[cfgDesc_Audio2]" : "=r"(d));
    return d;
}

/* Defined in xua_endpoint0.c */
extern const unsigned g_subSlot_Out_HS[OUTPUT_FORMAT_COUNT];
extern const unsigned g_sampRes_Out_HS[OUTPUT_FORMAT_COUNT];
extern const unsigned g_subSlot_In_HS[INPUT_FORMAT_COUNT];
extern const unsigned g_sampRes_In_HS[INPUT_FORMAT_COUNT];

#define DESC_INTERFACE      (0x04)
#define DESC_ENDPOINT       (0x05)
#define DESC_CS_INTERFACE   (0x24)
#define AUDIO_CLASS_CODE    (0x01)
#define AUDIOSTREAMING      (0x02)
#define AS_FORMAT_TYPE      (0x02)

#define MAX_ALTS            (8)

typedef struct
{
    unsigned subslot;
    unsigned resolution;
} stream_format_t;

/* Formats advertised by each alternate setting of the IN and OUT streaming
 * interfaces, indexed by alternate setting. Returns the highest alternate
 * setting seen in each direction. */
static void parse_stream_formats(stream_format_t in[MAX_ALTS], stream_format_t out[MAX_ALTS],
                                 unsigned *max_in_alt, unsigned *max_out_alt)
{
    const unsigned char *d = config_descriptor();
    const unsigned total = d[2] | (d[3] << 8);
    unsigned pos = 0;
    int streaming = 0;
    unsigned alt = 0;
    stream_format_t fmt = {0, 0};

    *max_in_alt = 0;
    *max_out_alt = 0;
    while (pos + 2 <= total)
    {
        const unsigned len = d[pos];
        const unsigned type = d[pos + 1];
        TEST_ASSERT_NOT_EQUAL_MESSAGE(0, len, "Zero-length descriptor");

        if (type == DESC_INTERFACE)
        {
            alt = d[pos + 3];
            streaming = (d[pos + 5] == AUDIO_CLASS_CODE) && (d[pos + 6] == AUDIOSTREAMING);
        }
        else if (streaming && (type == DESC_CS_INTERFACE) && (d[pos + 2] == AS_FORMAT_TYPE))
        {
            fmt.subslot = d[pos + 4];
            fmt.resolution = d[pos + 5];
        }
        else if (streaming && (type == DESC_ENDPOINT) && (alt > 0) && (alt < MAX_ALTS))
        {
            const unsigned is_in = (d[pos + 2] & 0x80) != 0;
            const unsigned is_data = ((d[pos + 3] >> 4) & 0x3) == 0; /* Not explicit feedback */
            if (is_data)
            {
                if (is_in)
                {
                    in[alt] = fmt;
                    *max_in_alt = alt;
                }
                else
                {
                    out[alt] = fmt;
                    *max_out_alt = alt;
                }
            }
        }
        pos += len;
    }
}

void test_stream_formats_config(void)
{
    /* The tables that Endpoint 0 uses must contain the format of the build
     * for each alternate setting. The alternate settings have different
     * subslot sizes, the input resolutions are different, and no input
     * resolution is equal to the output resolution of the same alternate
     * setting, or the checks below could not tell them apart */
    TEST_ASSERT_EQUAL_INT(3, INPUT_FORMAT_COUNT);
    TEST_ASSERT_EQUAL_INT(3, OUTPUT_FORMAT_COUNT);
    TEST_ASSERT_EQUAL_UINT(4, g_subSlot_In_HS[0]);
    TEST_ASSERT_EQUAL_UINT(2, g_subSlot_In_HS[1]);
    TEST_ASSERT_EQUAL_UINT(3, g_subSlot_In_HS[2]);
    TEST_ASSERT_EQUAL_UINT(32, g_sampRes_In_HS[0]);
    TEST_ASSERT_EQUAL_UINT(16, g_sampRes_In_HS[1]);
    TEST_ASSERT_EQUAL_UINT(24, g_sampRes_In_HS[2]);
    TEST_ASSERT_EQUAL_UINT(4, g_subSlot_Out_HS[0]);
    TEST_ASSERT_EQUAL_UINT(3, g_subSlot_Out_HS[1]);
    TEST_ASSERT_EQUAL_UINT(2, g_subSlot_Out_HS[2]);
    TEST_ASSERT_EQUAL_UINT(24, g_sampRes_Out_HS[0]);
    TEST_ASSERT_EQUAL_UINT(24, g_sampRes_Out_HS[1]);
    TEST_ASSERT_EQUAL_UINT(16, g_sampRes_Out_HS[2]);
}

void test_stream_formats_input_alternates(void)
{
    stream_format_t in[MAX_ALTS] = {{0, 0}}, out[MAX_ALTS] = {{0, 0}};
    unsigned max_in_alt, max_out_alt;
    parse_stream_formats(in, out, &max_in_alt, &max_out_alt);

    TEST_ASSERT_EQUAL_UINT_MESSAGE(INPUT_FORMAT_COUNT, max_in_alt, "Input alternate settings");
    for (unsigned alt = 1; alt <= INPUT_FORMAT_COUNT; alt++)
    {
        TEST_ASSERT_EQUAL_UINT_MESSAGE(g_subSlot_In_HS[alt - 1], in[alt].subslot, "Input bSubslotSize");
        TEST_ASSERT_EQUAL_UINT_MESSAGE(g_sampRes_In_HS[alt - 1], in[alt].resolution, "Input bBitResolution");
    }
}

void test_stream_formats_output_alternates(void)
{
    stream_format_t in[MAX_ALTS] = {{0, 0}}, out[MAX_ALTS] = {{0, 0}};
    unsigned max_in_alt, max_out_alt;
    parse_stream_formats(in, out, &max_in_alt, &max_out_alt);

    TEST_ASSERT_EQUAL_UINT_MESSAGE(OUTPUT_FORMAT_COUNT, max_out_alt, "Output alternate settings");
    for (unsigned alt = 1; alt <= OUTPUT_FORMAT_COUNT; alt++)
    {
        TEST_ASSERT_EQUAL_UINT_MESSAGE(g_subSlot_Out_HS[alt - 1], out[alt].subslot, "Output bSubslotSize");
        TEST_ASSERT_EQUAL_UINT_MESSAGE(g_sampRes_Out_HS[alt - 1], out[alt].resolution, "Output bBitResolution");
    }
}
