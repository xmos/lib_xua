// Copyright 2025-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/* This is a simple test that checks that the out stream exits and re-enters underflow as expected */

#include <platform.h>
#include <stdlib.h>
#include <stdint.h>
#include <stddef.h>

#define XASSERT_UNIT MAIN
#include "xassert.h"

#include "xua.h"
#include "xua_commands.h"
#include "usbaudio20.h"
#include "xc_ptr.h"

#include "debug_print.h"

#include "random.h"

#ifndef TEST_SEED
#include "test_seed.h"
#endif
#ifndef TEST_SEED
#error TEST_SEED not defined
#define TEST_SEED 1234
#endif

/* From xua_audiohub.xc */
extern unsigned samplesOut[NUM_USB_CHAN_OUT];
extern unsigned samplesIn[2][NUM_USB_CHAN_IN];
#if (DSD_CHANS_DAC > 0)
#include "dsd_support.h"
extern unsigned dsdMode;
#endif
#include "xua_audiohub_st.h"

#if NUM_USB_CHAN_IN != 2 || NUM_USB_CHAN_OUT != 2
#error The loop bounds in timing.xta require stereo playback and capture
#endif

#define TEST_SAMPLE_RATE_HZ            (DEFAULT_FREQ)
#define TEST_USB_FRAME_RATE_HZ         (8000) //HS
#define SUBSLOT_SIZE_BYTES             (4)
#define PACKET_SAMPLES_PER_CHAN        (TEST_SAMPLE_RATE_HZ/TEST_USB_FRAME_RATE_HZ)
#define PACKET_SIZE_NOMINAL_BYTES      (PACKET_SAMPLES_PER_CHAN * SUBSLOT_SIZE_BYTES) * (NUM_USB_CHAN_OUT)

#define UNDERFLOW_WORD                 (0xBADDA55)

typedef enum
{
    CHECK_STATIC = 100,
    CHECK_RAMP = 101,
    CHECK_COMMAND = 102,
} CheckType_t;

typedef enum
{
    GEN_RAMP = 200,
} GenType_t;

void CheckBuffer(unsigned buffer[length], size_t length, CheckType_t checkType, unsigned checkData)
{
    switch(checkType)
    {
        case CHECK_STATIC:
            for(size_t i = 0; i < length; i++)
            {
                if(buffer[i] != checkData)
                {
                    debug_printf("Expected %d (%x) got %d (%x)\n", checkData, checkData, buffer[i], buffer[i]);
                    assert(buffer[i] == checkData);
                }
            }
           break;

        case CHECK_RAMP:

            for(size_t i = 0; i < length; i++)
            {
                if(buffer[i] != checkData)
                {
                    debug_printf("Expected %d (%x) got %d (%x)\n", checkData, checkData, buffer[i], buffer[i]);
                    assert(buffer[i] == checkData);
                }
                checkData++;
            }
           break;

        default:
            assert(0 && msg("Bad command in CheckBuffer"));
            break;
    }
}

static void checkAudio(chanend c_stim_au, CheckType_t type, int expected)
{
    c_stim_au <: (int)type;
    c_stim_au <: expected;
    /* Complete this transfer before changing stream state or reporting PASS. */
    chkct(c_stim_au, XS1_CT_END);
}

/* With XUA_LOW_POWER_NON_STREAMING the audio hub gets a command when the
 * first stream starts and when the last stream stops. Without it, the audio
 * hub continues: a stream that does not change the playback format causes
 * no command. */
#define AUDIO_START   (XUA_LOW_POWER_NON_STREAMING ? XUA_AUD_SET_AUDIO_START : XUA_AUDCTL_NO_COMMAND)
#define AUDIO_STOP    (XUA_LOW_POWER_NON_STREAMING ? XUA_AUD_SET_AUDIO_STOP : XUA_AUDCTL_NO_COMMAND)

/* The word that the audio hub gets while no playback stream is active. In a
 * build with DSD it is PCM silence, which ends DoP in the audio hub. During
 * a playback stream, and in native DSD, it is the underflow word. */
#define STOPPED_WORD  ((DSD_CHANS_DAC > 0) ? 0 : UNDERFLOW_WORD)

/* The sample resolution of the next playback stream. The audio hub starts
 * with that of the first playback format. */
static int playbackSampRes = STREAM_FORMAT_OUTPUT_1_RESOLUTION_BITS;
/* The data format of the next playback stream. */
static int playbackDataFormat = UAC_FORMAT_TYPEI_PCM;
/* The DSD mode and the sample resolution of the last start command that the audio hub got. */
int g_audioHubDsdMode = -1;
int g_audioHubSampRes = 0;

/* Start or stop one stream, and check the command that the audio hub gets. */
static void setStream(chanend c_stim_au, chanend c_aud_ctl, int cmd, int numChans, int audioCommand)
{
    SET_SHARED_GLOBAL(g_formatChange_NumChans, numChans);
    SET_SHARED_GLOBAL(g_formatChange_SubSlot, SUBSLOT_SIZE_BYTES);
    SET_SHARED_GLOBAL(g_formatChange_SampRes, playbackSampRes);
    SET_SHARED_GLOBAL(g_formatChange_DataFormat, playbackDataFormat);
    SET_SHARED_GLOBAL(g_streamChangeOngoing, cmd);
    SET_SHARED_GLOBAL(g_streamChange_flag, cmd);
    /* Decouple disables the sample interrupt before it consumes the command. */
    while (cmd != XUA_AUDCTL_NO_COMMAND)
        GET_SHARED_GLOBAL(cmd, g_streamChange_flag);
    if (audioCommand != XUA_AUDCTL_NO_COMMAND)
        checkAudio(c_stim_au, CHECK_COMMAND, audioCommand);
    chkct(c_aud_ctl, XS1_CT_END);
}

#if (DSD_CHANS_DAC > 0)
/* Start one stream. It must restart the audio hub in the given DSD mode. */
static void startStreamInMode(chanend c_stim_au, chanend c_aud_ctl, int cmd, int numChans, int expectedMode)
{
    int mode;
    SET_SHARED_GLOBAL(g_audioHubDsdMode, -1);
    setStream(c_stim_au, c_aud_ctl, cmd, numChans, XUA_AUD_SET_AUDIO_START);
    GET_SHARED_GLOBAL(mode, g_audioHubDsdMode);
    assert(mode == expectedMode);
}
#endif

static void playback(chanend c_stim_au, chanend c_aud_ctl, int start)
{
    setStream(c_stim_au, c_aud_ctl, start ? XUA_AUDCTL_SET_STREAM_OUTPUT_START : XUA_AUDCTL_SET_STREAM_OUTPUT_STOP,
              NUM_USB_CHAN_OUT, start ? AUDIO_START : AUDIO_STOP);
}

#define STIM_AUDIO_DELAY (3000)
int stim(chanend c_stim_ep, chanend c_stim_au, chanend c_aud_ctl)
{
    timer t;
    unsigned time;
    playback(c_stim_au, c_aud_ctl, 1);
    t :> time;
    int rampCheck = 0;
    int fillLevel = 0;     // Expected fill level of buffer in bytes
    int pktCount = 0;

    random_generator_t rg = random_create_generator_from_seed(TEST_SEED);

    /* Expect underflow untill buffer fill level reaches OUT_BUFFER_PREFILL */
    while(fillLevel < OUT_BUFFER_PREFILL)
    {
        time += STIM_AUDIO_DELAY/2;
        t when timerafter(time) :> void;

        /* Note, technically we shouldn't be doing +/- for freqs like 44.1 but for this test it's a 'don't care' */
        int pktSizeAdjust = (int) (random_get_random_number(rg) % 3) - 1 ; // Rand number between -1 and 1

        pktSizeAdjust *= (NUM_USB_CHAN_OUT * SUBSLOT_SIZE_BYTES);
        int pktSize = PACKET_SIZE_NOMINAL_BYTES + pktSizeAdjust;

        c_stim_ep <: (int) GEN_RAMP;
        c_stim_ep <: (int) pktSize;

        fillLevel += pktSize;
        fillLevel += 4; // Length stored in sample buffer

        pktCount++;

        time += STIM_AUDIO_DELAY/2;
        t when timerafter(time) :> void;

        checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);

    }

    time += STIM_AUDIO_DELAY;
    t when timerafter(time) :> void;

    /* We have inserted "fillLevel" bytes into buffer. Drain samples and check ensure they are provided as expected.
     * We then expect the buffer to enter underflow state once again */
    for(int i = 0; i < fillLevel - (pktCount * sizeof(unsigned)); i += (NUM_USB_CHAN_OUT * SUBSLOT_SIZE_BYTES))
    {
        checkAudio(c_stim_au, CHECK_RAMP, rampCheck);
        rampCheck += (NUM_USB_CHAN_OUT); // Note, AudioHub receives in NUM_USB_CHAN_OUT sized blocks

        time += STIM_AUDIO_DELAY;
        t when timerafter(time) :> void;

    }

    checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);

    /* Stop part way through a packet, with another receive already armed.
     * Keep the ramp continuous across streams so a stale or skipped packet
     * cannot look like the first packet of the next stream. */
    for (int stream = 0; stream < 2; ++stream)
    {
        int firstSample = rampCheck;
        for (int bytes = 0; bytes < OUT_BUFFER_PREFILL; bytes += PACKET_SIZE_NOMINAL_BYTES + 4)
        {
            c_stim_ep <: (int)GEN_RAMP;
            c_stim_ep <: (int)PACKET_SIZE_NOMINAL_BYTES;
            rampCheck += PACKET_SIZE_NOMINAL_BYTES / sizeof(unsigned);
            t :> time;
            t when timerafter(time + STIM_AUDIO_DELAY) :> void;
        }
        checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);
        checkAudio(c_stim_au, CHECK_RAMP, firstSample);
        if (stream == 0)
        {
            playback(c_stim_au, c_aud_ctl, 0);
            playback(c_stim_au, c_aud_ctl, 1);
        }
    }

    /* A packet completes while decouple changes the sample rate, then playback
     * starts before decouple sees the completion. Decouple must discard it:
     * the packet is at the previous write pointer, not in the reset FIFO. */
    {
        int cmd = XUA_AUDCTL_SET_SAMPLE_FREQ;
        SET_SHARED_GLOBAL(g_streamChange_sampFreq, TEST_SAMPLE_RATE_HZ);
        SET_SHARED_GLOBAL(g_streamChangeOngoing, cmd);
        SET_SHARED_GLOBAL(g_streamChange_flag, cmd);
        /* Decouple now waits for the audio hub, with the endpoint ready. */
        while (cmd != XUA_AUDCTL_NO_COMMAND)
            GET_SHARED_GLOBAL(cmd, g_streamChange_flag);

        c_stim_ep <: (int)GEN_RAMP;
        c_stim_ep <: (int)PACKET_SIZE_NOMINAL_BYTES;
        rampCheck += PACKET_SIZE_NOMINAL_BYTES / sizeof(unsigned);
        unsigned completed = 0;
        while (!completed)
            GET_SHARED_GLOBAL(completed, g_aud_from_host_flag);

        /* The rate change ends with "continue", thus decouple sees this
         * command before the completion. */
        cmd = XUA_AUDCTL_SET_STREAM_OUTPUT_START;
        SET_SHARED_GLOBAL(g_formatChange_NumChans, NUM_USB_CHAN_OUT);
        SET_SHARED_GLOBAL(g_formatChange_SubSlot, SUBSLOT_SIZE_BYTES);
        SET_SHARED_GLOBAL(g_formatChange_SampRes, STREAM_FORMAT_OUTPUT_1_RESOLUTION_BITS);
        SET_SHARED_GLOBAL(g_formatChange_DataFormat, UAC_FORMAT_TYPEI_PCM);
        SET_SHARED_GLOBAL(g_streamChange_flag, cmd);

        checkAudio(c_stim_au, CHECK_COMMAND, XUA_AUDCTL_SET_SAMPLE_FREQ);
        chkct(c_aud_ctl, XS1_CT_END);
        while (cmd != XUA_AUDCTL_NO_COMMAND)
            GET_SHARED_GLOBAL(cmd, g_streamChange_flag);
        /* Playback was active already, thus the audio hub gets no command. */
        chkct(c_aud_ctl, XS1_CT_END);

        int firstSample = rampCheck;
        for (int bytes = 0; bytes < OUT_BUFFER_PREFILL; bytes += PACKET_SIZE_NOMINAL_BYTES + 4)
        {
            c_stim_ep <: (int)GEN_RAMP;
            c_stim_ep <: (int)PACKET_SIZE_NOMINAL_BYTES;
            rampCheck += PACKET_SIZE_NOMINAL_BYTES / sizeof(unsigned);
            t :> time;
            t when timerafter(time + STIM_AUDIO_DELAY) :> void;
        }
        checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);
        checkAudio(c_stim_au, CHECK_RAMP, firstSample);
    }

    /* Playback stops last, with a part of a packet in the FIFO. Decouple
     * discards these samples. Capture then starts. The audio hub must get no
     * sample of the stopped playback stream. */
    playback(c_stim_au, c_aud_ctl, 0);
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_INPUT_START, NUM_USB_CHAN_IN, AUDIO_START);
    for (int i = 0; i < 2 * PACKET_SAMPLES_PER_CHAN; ++i)
        checkAudio(c_stim_au, CHECK_STATIC, STOPPED_WORD);

    /* Playback starts while capture is active. It begins with its own first sample. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_START, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    {
        int firstSample = rampCheck;
        for (int bytes = 0; bytes < OUT_BUFFER_PREFILL; bytes += PACKET_SIZE_NOMINAL_BYTES + 4)
        {
            c_stim_ep <: (int)GEN_RAMP;
            c_stim_ep <: (int)PACKET_SIZE_NOMINAL_BYTES;
            rampCheck += PACKET_SIZE_NOMINAL_BYTES / sizeof(unsigned);
            t :> time;
            t when timerafter(time + STIM_AUDIO_DELAY) :> void;
        }
        checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);
        checkAudio(c_stim_au, CHECK_RAMP, firstSample);
    }

    /* A packet completes before the last stream stops, but decouple sees the
     * stop first. It has the maximum size, thus it alone is the prefill.
     * Decouple must discard it. Start with an empty FIFO: the rate change
     * resets the write pointer, and the packet must be at that pointer. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_INPUT_STOP, NUM_USB_CHAN_IN, XUA_AUDCTL_NO_COMMAND);
    playback(c_stim_au, c_aud_ctl, 0);
    playback(c_stim_au, c_aud_ctl, 1);
    {
        int cmd = XUA_AUDCTL_SET_SAMPLE_FREQ;
        SET_SHARED_GLOBAL(g_streamChange_sampFreq, TEST_SAMPLE_RATE_HZ);
        SET_SHARED_GLOBAL(g_streamChangeOngoing, cmd);
        SET_SHARED_GLOBAL(g_streamChange_flag, cmd);
        /* Decouple now waits for the audio hub, with the endpoint ready. */
        while (cmd != XUA_AUDCTL_NO_COMMAND)
            GET_SHARED_GLOBAL(cmd, g_streamChange_flag);

        c_stim_ep <: (int)GEN_RAMP;
        c_stim_ep <: (int)(OUT_BUFFER_PREFILL - 4);
        rampCheck += (OUT_BUFFER_PREFILL - 4) / sizeof(unsigned);
        unsigned completed = 0;
        while (!completed)
            GET_SHARED_GLOBAL(completed, g_aud_from_host_flag);

        /* The rate change ends with "continue", thus decouple sees this
         * command before the completion. */
        cmd = XUA_AUDCTL_SET_STREAM_OUTPUT_STOP;
        SET_SHARED_GLOBAL(g_streamChange_flag, cmd);

        checkAudio(c_stim_au, CHECK_COMMAND, XUA_AUDCTL_SET_SAMPLE_FREQ);
        chkct(c_aud_ctl, XS1_CT_END);
        while (cmd != XUA_AUDCTL_NO_COMMAND)
            GET_SHARED_GLOBAL(cmd, g_streamChange_flag);
        if (AUDIO_STOP != XUA_AUDCTL_NO_COMMAND)
            checkAudio(c_stim_au, CHECK_COMMAND, AUDIO_STOP);
        chkct(c_aud_ctl, XS1_CT_END);
    }
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_INPUT_START, NUM_USB_CHAN_IN, AUDIO_START);
    for (int i = 0; i < 2 * PACKET_SAMPLES_PER_CHAN; ++i)
        checkAudio(c_stim_au, CHECK_STATIC, STOPPED_WORD);

    /* The next playback stream arms the endpoint again and starts with its own first sample. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_START, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    {
        int firstSample = rampCheck;
        for (int bytes = 0; bytes < OUT_BUFFER_PREFILL; bytes += PACKET_SIZE_NOMINAL_BYTES + 4)
        {
            c_stim_ep <: (int)GEN_RAMP;
            c_stim_ep <: (int)PACKET_SIZE_NOMINAL_BYTES;
            rampCheck += PACKET_SIZE_NOMINAL_BYTES / sizeof(unsigned);
            t :> time;
            t when timerafter(time + STIM_AUDIO_DELAY) :> void;
        }
        checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);
        checkAudio(c_stim_au, CHECK_RAMP, firstSample);
    }

    /* A playback stream with a different sample resolution starts while
     * capture is active. The audio hub must restart with that resolution,
     * also without XUA_LOW_POWER_NON_STREAMING. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_STOP, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    playbackSampRes = 16;
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_START, NUM_USB_CHAN_OUT, XUA_AUD_SET_AUDIO_START);
    {
        int sampRes;
        GET_SHARED_GLOBAL(sampRes, g_audioHubSampRes);
        assert(sampRes == 16);
    }
    /* The same resolution again causes no command. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_STOP, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_START, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    for (int i = 0; i < 2 * PACKET_SAMPLES_PER_CHAN; ++i)
        checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);

#if (DSD_CHANS_DAC > 0)
    /* A native DSD playback stream restarts the audio hub in that mode. The
     * same format again causes no command. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_STOP, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    playbackDataFormat = UAC_FORMAT_TYPEI_RAW_DATA;
    startStreamInMode(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_START, NUM_USB_CHAN_OUT, DSD_MODE_NATIVE);
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_STOP, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_START, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);

    /* The native DSD playback stream stops. The audio hub stays in native
     * DSD and continues to get its underflow word, which is DSD silence. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_STOP, NUM_USB_CHAN_OUT, XUA_AUDCTL_NO_COMMAND);
    checkAudio(c_stim_au, CHECK_STATIC, UNDERFLOW_WORD);

    /* Both streams stop. A capture stream that then starts alone must get
     * PCM, not the DSD mode of the playback stream that stopped. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_INPUT_STOP, NUM_USB_CHAN_IN, AUDIO_STOP);
    startStreamInMode(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_INPUT_START, NUM_USB_CHAN_IN, DSD_MODE_OFF);
    checkAudio(c_stim_au, CHECK_STATIC, STOPPED_WORD);

    /* The audio hub is now in PCM. A capture stream that starts alone again
     * does not restart it. */
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_INPUT_STOP, NUM_USB_CHAN_IN, AUDIO_STOP);
    setStream(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_INPUT_START, NUM_USB_CHAN_IN, AUDIO_START);

    /* The next native DSD playback stream selects its mode again. */
    startStreamInMode(c_stim_au, c_aud_ctl, XUA_AUDCTL_SET_STREAM_OUTPUT_START, NUM_USB_CHAN_OUT, DSD_MODE_NATIVE);
#endif

    c_stim_au <: -1;
    printstr("PASS\n");
    exit(0);

    return 0;
}

int Fake_XUA_AudioHub(chanend c_aud, chanend c_stim)
{
    int readBuffNo = 0;
    unsigned underflowWord = UNDERFLOW_WORD;
    int checkType;
    int checkData;

    while(1)
    {
        c_stim :> checkType;

        if(checkType == -1)
            return 0;
        c_stim :> checkData;

        unsigned command = DoSampleTransfer(c_aud, readBuffNo, underflowWord);

        if (checkType == CHECK_COMMAND)
        {
            assert(command == checkData);
            if (command == XUA_AUD_SET_AUDIO_START)
            {
                SET_SHARED_GLOBAL(g_audioHubDsdMode, inuint(c_aud));
                SET_SHARED_GLOBAL(g_audioHubSampRes, inuint(c_aud));
            }
            else if (command == XUA_AUDCTL_SET_SAMPLE_FREQ)
            {
                inuint(c_aud); /* Sample rate */
            }
            outct(c_aud, XS1_CT_END);
        }
        else
        {
            assert(command == XUA_AUDCTL_NO_COMMAND);
            CheckBuffer(samplesOut, NUM_USB_CHAN_OUT, checkType, checkData);
        }
        outct(c_stim, XS1_CT_END);
    }

    return 0;
}

extern unsigned g_aud_from_host_flag;

int g_outEpReady = 0;
unsafe
{
    volatile int * unsafe gp_outEpReady = &g_outEpReady;
    volatile unsigned * unsafe gp_pktBuffer;
    volatile unsigned * unsafe gp_pktBuffer0;
}


/* This will be called by decouple */
XUD_Result_t XUD_SetReady_OutPtr(XUD_ep ep, unsigned addr)
{
    unsigned change;
    GET_SHARED_GLOBAL(change, g_streamChangeOngoing);
    assert(g_outEpReady == 0 || change == XUA_AUDCTL_SET_STREAM_OUTPUT_START);

    g_outEpReady = 1;

    unsafe
    {
        gp_pktBuffer = (unsigned * unsafe) addr;
    }

    return XUD_RES_OKAY;
}

/* Capture has no endpoint in this test. Decouple only marks it ready. */
XUD_Result_t XUD_SetReady_InPtr(XUD_ep ep, unsigned addr, int length)
{
    return XUD_RES_OKAY;
}

extern unsigned outAudioBuff[];

int Fake_XUA_Buffer_Ep(chanend c_stim)
{
    int32_t pktLength;
    timer t;
    uint32_t time;
    t :> time;
    GenType_t genType;
    int rampVal = 0;
    size_t i = 0;
    unsigned * unsafe p_outAudioBuff;

    unsafe
    {
        p_outAudioBuff = &outAudioBuff[0];
    }

    xc_ptr aud_from_host_buffer = 0;
    SET_SHARED_GLOBAL(g_aud_from_host_flag, 1);
    SET_SHARED_GLOBAL(g_aud_to_host_flag, 1);

    while(!aud_from_host_buffer)
        GET_SHARED_GLOBAL(aud_from_host_buffer, g_aud_from_host_buffer);

    while(1)
    {
        c_stim :> genType;
        c_stim :> pktLength; // Packet length in bytes

        /* Only one command currenly supported */
        assert(genType == GEN_RAMP);

        /* Wait for decouple to mark EP as ready */
        unsafe{
            while(!*gp_outEpReady);
            *gp_outEpReady = 0;
        }

        i++;
        GET_SHARED_GLOBAL(aud_from_host_buffer, g_aud_from_host_buffer);
        //debug_printf("BUFFER_EP pkt %d; writing length %d to %d\n", i, pktLength, aud_from_host_buffer);
        assert(aud_from_host_buffer == gp_pktBuffer-1);
        write_via_xc_ptr(aud_from_host_buffer, pktLength); // aud_from_host_buffer is gp_pktBuffer--

        /* Populate buffer with data - emulating XUD */
        for(int i = 0; i < pktLength/sizeof(int); i++)
        unsafe
        {
            *(gp_pktBuffer++) = rampVal++;
        }

        /* Wait some time emulating delay before receiving packet */
        t when timerafter(time + 100) :> void;

        /* Sync with decouple thread */
        SET_SHARED_GLOBAL(g_aud_from_host_flag, 1);
    }

    return 0;
}


static void DecoupleWrapper(chanend c_aud_ctl, chanend c_out)
{
    SET_SHARED_GLOBAL(buffer_aud_ctl_chan, c_aud_ctl);
    XUA_Buffer_Decouple(c_out);
}

int main(void)
{
    chan c_stim_ep;
    chan c_stim_au;
    chan c_out;
    chan c_aud_ctl;

    par
    {
        on tile[0]:
        {
            par
            {
                Fake_XUA_Buffer_Ep(c_stim_ep);
                DecoupleWrapper(c_aud_ctl, c_out);
                Fake_XUA_AudioHub(c_out, c_stim_au);
                stim(c_stim_ep, c_stim_au, c_aud_ctl);
            }
        }
    }

    return 0;
}
