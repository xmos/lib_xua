// Copyright 2025-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/* Check USB IN FIFO overflow and recovery with high-speed packets. */

#include <platform.h>
#include <stdlib.h>
#include <stdint.h>
#include <stddef.h>

#define XASSERT_UNIT MAIN
#include "xassert.h"

#include "xua.h"
#include "xua_commands.h"
#include "xc_ptr.h"

#include "debug_print.h"

#include "random.h"

#if !defined(TEST_ARMED) && !defined(TEST_PENDING)
#include "test_seed.h"
#ifndef TEST_SEED
#error TEST_SEED not defined
#endif
#endif

/* From xua_audiohub.xc */
extern unsigned samplesOut[NUM_USB_CHAN_OUT];
extern unsigned samplesIn[2][XUA_MAX(NUM_USB_CHAN_IN, I2S_CHANS_ADC)];
#include "xua_audiohub_st.h"

/* From decouple.xc */
extern int g_aud_to_host_fill_level;
extern xc_ptr g_aud_to_host_wrptr;
extern xc_ptr g_aud_to_host_rdptr;
extern xc_ptr aud_to_host_fifo_start;
extern xc_ptr aud_to_host_fifo_end;

#define TEST_SAMPLE_RATE_HZ            (DEFAULT_FREQ)
#define TEST_USB_FRAME_RATE_HZ         (8000) //HS
/* The stream uses the first input format, or the second one */
#if defined(TEST_INPUT_FORMAT) && (TEST_INPUT_FORMAT == 2)
#define SUBSLOT_SIZE_BYTES             HS_STREAM_FORMAT_INPUT_2_SUBSLOT_BYTES
#else
#define SUBSLOT_SIZE_BYTES             HS_STREAM_FORMAT_INPUT_1_SUBSLOT_BYTES
#endif
#define PACKET_SAMPLES_PER_CHAN        (TEST_SAMPLE_RATE_HZ/TEST_USB_FRAME_RATE_HZ)
#define NEW_SAMPLE_RATE_HZ             (TEST_SAMPLE_RATE_HZ == 48000 ? 96000 : 48000)
#define PACKET_SIZE_NOMINAL_BYTES      (PACKET_SAMPLES_PER_CHAN * SUBSLOT_SIZE_BYTES * NUM_USB_CHAN_IN)

#define CMD_CHECK_UNDERFLOW            (1)
#define CMD_CHECK_RAMP                 (2)
#define CMD_CHECK_RAMP_START_OFFSET    (3)
#define CMD_GEN_RAMP                   (4)
#define CMD_DIE                        (5)
#define CMD_CHANGE_RATE                (6)
#define CMD_SEND_NO_COMPLETION         (7)
#define CMD_COMPLETION                 (8)

#define RAMP_START_VALUE               (100)

static unsigned ramp_sample(unsigned ramp)
{
    /* Vary all three payload bytes so a missing final byte is visible. */
    return SUBSLOT_SIZE_BYTES == 3 ? 0x81713100u + ramp * 0x01010100u : ramp;
}

static int packet_bytes(int frames)
{
    return 4 + ((frames * NUM_USB_CHAN_IN * SUBSLOT_SIZE_BYTES + 3) & ~3);
}

void GetADCCounts(unsigned samFreq, int &min, int &mid, int &max);

/* From decouple.xc */
extern unsigned audioBuffIn[];

int g_inEpReady = 0;
int g_inEpLength = 0;

unsafe
{
    volatile int * unsafe gp_inEpReady = &g_inEpReady;
    volatile int * unsafe gp_inEpLength = &g_inEpLength;
    volatile unsigned * unsafe gp_pktBuffer;
}


#define DELAY 2000
static inline void Trigger_audiohub(chanend c, unsigned cmd, int count)
{
    timer t;
    unsigned time;
    for(int i = 0; i < count; i++)
    {
        c <: cmd;
        t :> time;
        /* The channel synchronises successive requests. Leave time for
         * the final interrupt to commit the packet before observing it. */
        t when timerafter(time + (i + 1 == count ? DELAY : 500)) :> void;
    }
}

static inline void Trigger_EP_Buffer(chanend c, unsigned cmd)
{
    timer t;
    unsigned time;
    c <: cmd;
    t :> time;
    t when timerafter(time+DELAY) :> void;
}

static inline void Trigger_EP_Buffer_ramp_start_offset(chanend c, unsigned cmd, int start)
{
    timer t;
    unsigned time;
    c <: cmd;
    c <: start;
    t :> time;
    t when timerafter(time+DELAY) :> void;
}


/* Buffering uses this to size packets */
extern unsigned g_speed;

#if defined(TEST_ARMED) || defined(TEST_PENDING)
/* Count the packets written until the interrupt handler discards data. */
static int overflow(chanend c_stim_au, int frames)
{
    int before, after;
    int packets = 0;
    do
    {
        GET_SHARED_GLOBAL(before, g_aud_to_host_fill_level);
        Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, frames);
        packets++;
        GET_SHARED_GLOBAL(after, g_aud_to_host_fill_level);
    } while (after >= before);
    return packets;
}
#endif

#if defined(TEST_ARMED)
/* Leave the first data packet with XUD. The producer must not replace it
 * or overwrite its samples, even when it fills the free space again. */
static void check_armed_packet(chanend c_stim_ep, chanend c_stim_au,
                               int firstSample, int firstFrames, int frames)
{
    Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, firstFrames + frames);
    Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_UNDERFLOW);
    unsigned armed;
    unsafe
    {
        assert(*gp_inEpReady && *gp_inEpLength == firstFrames * NUM_USB_CHAN_IN * SUBSLOT_SIZE_BYTES);
        armed = (unsigned) gp_pktBuffer;
    }

    int packets = 0;
    for (int i = 0; i < 2; i++)
    {
        packets += overflow(c_stim_au, frames);
        unsafe
        {
            assert(*gp_inEpReady);
            if ((unsigned) gp_pktBuffer != armed)
            {
                printstrln("Replaced the armed packet");
                exit(1);
            }
        }
    }
    Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, frames);
    unsafe
    {
        assert(*gp_inEpReady && (unsigned) gp_pktBuffer == armed);
        assert(*gp_inEpLength == firstFrames * NUM_USB_CHAN_IN * SUBSLOT_SIZE_BYTES);
    }

    /* The armed packet, the third retained packet and the new packet. */
    Trigger_EP_Buffer_ramp_start_offset(c_stim_ep, CMD_CHECK_RAMP_START_OFFSET, firstSample);
    Trigger_EP_Buffer_ramp_start_offset(c_stim_ep, CMD_CHECK_RAMP_START_OFFSET,
                                        firstSample + (firstFrames + frames) * NUM_USB_CHAN_IN);
    Trigger_EP_Buffer_ramp_start_offset(c_stim_ep, CMD_CHECK_RAMP_START_OFFSET,
                                        firstSample + (firstFrames + (packets + 1) * frames) * NUM_USB_CHAN_IN);
}
#elif defined(TEST_PENDING)
/* XUD has sent the packet but decouple has not received its completion.
 * A replacement here would be removed by the wrong completion. */
static void check_pending_completion(chanend c_stim_ep, chanend c_stim_au, int frames)
{
    Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, 2 * frames);
    Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_UNDERFLOW);
    unsafe
    {
        assert(*gp_inEpReady && *gp_inEpLength == frames * NUM_USB_CHAN_IN * SUBSLOT_SIZE_BYTES);
    }
    Trigger_EP_Buffer(c_stim_ep, CMD_SEND_NO_COMPLETION);
    unsafe
    {
        assert(!*gp_inEpReady);
    }
    overflow(c_stim_au, frames);
    unsafe
    {
        if (*gp_inEpReady)
        {
            printstrln("Rearmed before completion");
            exit(1);
        }
    }
    Trigger_EP_Buffer(c_stim_ep, CMD_COMPLETION);
    Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_RAMP);
    Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_RAMP);
}
#endif

int stim(chanend c_stim_ep, chanend c_stim_au)
{
    int pktSamplesPerChan = PACKET_SAMPLES_PER_CHAN;
    unsigned aud_to_host_buf_fill_level;
    timer t;
    unsigned time;
    t :> time;

    /* We need to set feedback value such that decouple appropriately sized packets */
    g_speed = (pktSamplesPerChan << 16);

    time += 3000; // Large delay to give all the threads time to start
    t when timerafter(time) :> time;

#if defined(TEST_ARMED)
    check_armed_packet(c_stim_ep, c_stim_au, RAMP_START_VALUE, pktSamplesPerChan, pktSamplesPerChan);
#elif defined(TEST_PENDING)
    check_pending_completion(c_stim_ep, c_stim_au, pktSamplesPerChan);
#else
    random_generator_t rg = random_create_generator_from_seed(TEST_SEED);
    int total_samples_written_per_channel = 0;
    int currentPktSamples = pktSamplesPerChan;
    int prev_fill_level = 0;
    int nextPktSamples;
    unsigned rdptr, wrptr, start, end;

    GET_SHARED_GLOBAL(start, aud_to_host_fifo_start);
    GET_SHARED_GLOBAL(end, aud_to_host_fifo_end);
    GET_SHARED_GLOBAL(rdptr, g_aud_to_host_rdptr);
    GET_SHARED_GLOBAL(wrptr, g_aud_to_host_wrptr);

    debug_printf("Buffer start: %u, end: %u, rdptr: %u, wrptr: %u\n", start, end, rdptr, wrptr);

    for(int iter=0; iter<3; iter++)
    {
        printstr("Iter ");
        printintln(iter);

        if (iter == 2)
        {
            if (SUBSLOT_SIZE_BYTES == 3)
            {
                /* Discard a partial word at the rate change. */
                Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, 1);
                total_samples_written_per_channel++;
            }
            /* Check recovery after a rate change on an open stream. */
            pktSamplesPerChan = NEW_SAMPLE_RATE_HZ / TEST_USB_FRAME_RATE_HZ;
            currentPktSamples = pktSamplesPerChan;
            g_speed = pktSamplesPerChan << 16;
            Trigger_EP_Buffer(c_stim_ep, CMD_CHANGE_RATE);
            Trigger_audiohub(c_stim_au, CMD_CHANGE_RATE, 1);

            if (SUBSLOT_SIZE_BYTES == 3)
            {
                /* Check the first packet before overflow can discard it. */
                Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, 2 * pktSamplesPerChan);
                Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_UNDERFLOW);
                int first = RAMP_START_VALUE + total_samples_written_per_channel * NUM_USB_CHAN_IN;
                Trigger_EP_Buffer_ramp_start_offset(c_stim_ep, CMD_CHECK_RAMP_START_OFFSET, first);
                Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_RAMP);
                total_samples_written_per_channel += 2 * pktSamplesPerChan;
            }
        }

        int previousPktSamples = 0;
        // Empty -> overflow -> handle overflow
        while(1)
        {
            /* Setup next packet sizing */
            if (SUBSLOT_SIZE_BYTES == 3 && iter == 0)
            {
                /* #629: five and seven mono samples leave three and one bytes. */
                nextPktSamples = currentPktSamples == 5 ? 7 : 5;
            }
            else if (SUBSLOT_SIZE_BYTES == 3 && iter == 1)
            {
                /* A packet of seven mono samples has 21 bytes, and uses a
                 * length word and 24 bytes in the FIFO. Fill the FIFO until
                 * it has space for the 21 bytes but not for the 24 bytes,
                 * then send that packet. Decouple must find the overflow
                 * from the size that the packet has in the FIFO. */
                int remaining = BUFF_SIZE_IN - (24 + (BUFF_SIZE_IN & 3))
                                - prev_fill_level - packet_bytes(currentPktSamples);
                nextPktSamples = (remaining % packet_bytes(5)) ? 7 : (remaining ? 5 : 7);
            }
            else if (TEST_SAMPLE_RATE_HZ == 16000 && iter == 0)
            {
                /* Place one short packet just before overflow. Three packets
                 * (20 + 20 + 12 bytes) fit below the old 56-byte limit. */
                int freeBytes = BUFF_SIZE_IN - prev_fill_level;
                nextPktSamples = (freeBytes <= 3 * (PACKET_SIZE_NOMINAL_BYTES + 4)
                                  && currentPktSamples == 2) ? 1 : 2;
            }
            else if (TEST_SAMPLE_RATE_HZ == 44100 && iter < 2)
            {
                nextPktSamples = 5 + random_get_random_number(rg) % 2;
            }
            else
            {
                int pktSamplesAdjust = (int) (random_get_random_number(rg) % 3) - 1; // Rand number between -1 and 1
                nextPktSamples = pktSamplesPerChan + pktSamplesAdjust;
            }
            g_speed = (nextPktSamples << 16); // This has to be set before sending the current frame since empty space is made for the next packet at the end of the current packet itself.

            /* E.g. We expect 6 +/- 1 transfers per packet at 48000 */
            Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, currentPktSamples);

            total_samples_written_per_channel += currentPktSamples;

            GET_SHARED_GLOBAL(aud_to_host_buf_fill_level, g_aud_to_host_fill_level);

            if(prev_fill_level > aud_to_host_buf_fill_level)
            {
                // After writing the current packet, buffer fill level has fallen instead of risen => overflow detected and handled in handle_audio_request()
                printstrln("handle_audio_request: Overflow detected and handled");
                break;
            }
            previousPktSamples = currentPktSamples;
            currentPktSamples = nextPktSamples;
            prev_fill_level = aud_to_host_buf_fill_level;
        }

        // Verify that overflow recovery retains only the 2 most recent packets in the buffer.

        int total_samples_written = total_samples_written_per_channel * NUM_USB_CHAN_IN; // Total samples written by Audiohub into the buffer
        unsafe {
            debug_printf("Fill level after handling overflow = %d, full fill level = %d\n", aud_to_host_buf_fill_level, total_samples_written);
        }

        // Use the generated packet sizes, independent of the reported fill level.
        int post_overflow_recovery_samples_in_buf = (previousPktSamples + currentPktSamples) * NUM_USB_CHAN_IN;
        assert(aud_to_host_buf_fill_level == packet_bytes(previousPktSamples) + packet_bytes(currentPktSamples));
        currentPktSamples = nextPktSamples;

        // Ensure the buffer contains only the 2 most recent packets after recovery.
        // Calculate the first expected sample to be read after recovery.
        int first_expected_read_sample = RAMP_START_VALUE + (total_samples_written - post_overflow_recovery_samples_in_buf);

        printstr("Read till buffer empty\n");

        // Confirm underflow occurs after reading exactly 2 packets, validating correct overflow recovery.
        Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_UNDERFLOW); // Initially we should be in underflow

        Trigger_EP_Buffer_ramp_start_offset(c_stim_ep, CMD_CHECK_RAMP_START_OFFSET, first_expected_read_sample); // Check first packet

        Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_RAMP); // Check second packet

        Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_UNDERFLOW); // Back in underflow

        // Buffer fill level should be 0 now
        GET_SHARED_GLOBAL(rdptr, g_aud_to_host_rdptr);
        GET_SHARED_GLOBAL(wrptr, g_aud_to_host_wrptr);

        assert (rdptr == wrptr && msg("Buffer not empty when expected to be so"));
        printstr("Buffer empty\n");

        prev_fill_level = 0;
    }

    /* Leave a real data packet armed, not the initial silence packet.
     * Stop polling for long enough for the producer to reuse its FIFO
     * address. The endpoint must then hold the older retained packet. */
    g_speed = pktSamplesPerChan << 16;
    Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, currentPktSamples + pktSamplesPerChan);
    total_samples_written_per_channel += currentPktSamples + pktSamplesPerChan;
    Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_UNDERFLOW);
    unsafe {
        assert(*gp_inEpReady && *gp_inEpLength == currentPktSamples * NUM_USB_CHAN_IN * SUBSLOT_SIZE_BYTES);
    }

    int overflows = 0;
    GET_SHARED_GLOBAL(prev_fill_level, g_aud_to_host_fill_level);
    while (overflows < 2)
    {
        Trigger_audiohub(c_stim_au, CMD_GEN_RAMP, pktSamplesPerChan);
        total_samples_written_per_channel += pktSamplesPerChan;
        GET_SHARED_GLOBAL(aud_to_host_buf_fill_level, g_aud_to_host_fill_level);
        if (aud_to_host_buf_fill_level < prev_fill_level)
            ++overflows;
        prev_fill_level = aud_to_host_buf_fill_level;
    }

    /* The discarded packet must not be sent. Both retained packets must be. */
    const int retainedStart = RAMP_START_VALUE
            + (total_samples_written_per_channel - 2 * pktSamplesPerChan) * NUM_USB_CHAN_IN;
    Trigger_EP_Buffer_ramp_start_offset(c_stim_ep, CMD_CHECK_RAMP_START_OFFSET, retainedStart);
    Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_RAMP);
#endif
    Trigger_EP_Buffer(c_stim_ep, CMD_CHECK_UNDERFLOW);
    GET_SHARED_GLOBAL(aud_to_host_buf_fill_level, g_aud_to_host_fill_level);
    assert(aud_to_host_buf_fill_level == 0);

    printstr("End test\n");
    // End the test
    t :> time;
    t when timerafter(time + 1000) :> time;
    /* Kill decouple */
    SET_SHARED_GLOBAL(g_streamChange_flag, XUA_EXIT);

    t when timerafter(time + 100) :> void;
    /* kill the test cores */
    c_stim_au <: CMD_DIE;
    c_stim_ep <: CMD_DIE;

    int tmp = XUA_EXIT;
    while(tmp != XUA_AUDCTL_NO_COMMAND)
        GET_SHARED_GLOBAL(tmp, g_streamChange_flag);
    printstr("PASS\n");
    return 0;
}

/* Generates a simple ramp as audio data */
int Fake_XUA_AudioHub(chanend c_aud, chanend c_stim)
{
    int readBuffNo = 0;
    unsigned underflowWord = 0;
    int cmd;
    int ramp = RAMP_START_VALUE; /* Start at something other than 0 just to avoid confusing with underflow */

    timer t;
    unsigned time;
    t :> time;

    // At the very start, a XUA_AUD_SET_AUDIO_START is expected from decoupler to set things going
    t when timerafter(time + 100) :> void; // Give decoupler time to start
    unsigned command = DoSampleTransfer(c_aud, readBuffNo, underflowWord);
    assert (command == XUA_AUD_SET_AUDIO_START && msg("Unexpected command"));
    int dsdMode = inuint(c_aud);
    int curSamRes_DAC = inuint(c_aud);
    outct(c_aud, XS1_CT_END);


    while(1)
    {
        c_stim :> cmd;

        if(cmd == CMD_DIE)
        {
            outct(c_aud, XS1_CT_END);
            chkct(c_aud, XS1_CT_END);
            return 0;
        }
        else if (cmd == CMD_CHANGE_RATE)
        {
            command = DoSampleTransfer(c_aud, readBuffNo, underflowWord);
            assert(command == XUA_AUDCTL_SET_SAMPLE_FREQ);
            unsigned rate = inuint(c_aud);
            assert(rate == NEW_SAMPLE_RATE_HZ);
            outct(c_aud, XS1_CT_END);
        }
        else
        {
            for(int i = 0; i < NUM_USB_CHAN_IN; i++)
            {
                samplesIn[readBuffNo][i] = ramp_sample(ramp++);
            }
            unsigned command = DoSampleTransfer(c_aud, readBuffNo, underflowWord);
            readBuffNo = !readBuffNo;
        }
    }

    return 0;
}

/* This will be called by decouple */
XUD_Result_t XUD_SetReady_InPtr(XUD_ep ep, unsigned addr, int length)
{
    unsafe
    {
        /* As in XUD, a call for a ready endpoint replaces its packet. */
        gp_pktBuffer = (unsigned * unsafe) addr;
        *gp_inEpLength = length;
        *gp_inEpReady = 1;
    }

    return XUD_RES_OKAY;
}


/* Checks the contents of audio packets based on the info received from the stim() task */
int Fake_XUA_Buffer_Ep(chanend c_stim, chanend c_aud_ctl)
{
    timer t;
    uint32_t time;
    t :> time;
    int length;
    int cmd;
    int ramp = RAMP_START_VALUE; /* Start at something other than 0 just to avoid confusing with underflow */

    /* Decouple waits for this to be set before doing anything. It then resets it */
    SET_SHARED_GLOBAL(g_aud_to_host_flag, 1);

    /* Decouple won't mark the IN EP ready to send data until it receives a SET_STREAM_FORMAT_IN */
    // TODO change to SET_SAMPLE_RATE?
    SET_SHARED_GLOBAL(g_formatChange_NumChans, NUM_USB_CHAN_IN);
    SET_SHARED_GLOBAL(g_formatChange_SubSlot, SUBSLOT_SIZE_BYTES);
    SET_SHARED_GLOBAL(g_formatChange_SampRes, SUBSLOT_SIZE_BYTES * 8);
    SET_SHARED_GLOBAL(g_streamChange_flag, XUA_AUDCTL_SET_STREAM_INPUT_START);

    /* Note this would normally be received by the Endpoint0 task */
    chkct(c_aud_ctl, XS1_CT_END);

    while(1)
    {
        c_stim :> cmd;
        if(cmd == CMD_CHECK_RAMP_START_OFFSET)
        {
            c_stim :> ramp; // overwrite the point we want to start checking from
        }

        if (cmd == CMD_DIE)
        {
            return 0;
        }

        if (cmd == CMD_COMPLETION)
        {
            SET_SHARED_GLOBAL(g_aud_to_host_flag, 1);
            continue;
        }

        if (cmd == CMD_CHANGE_RATE)
        {
            /* The rate change replaces the armed silence packet. */
            unsafe
            {
                assert(*gp_inEpReady);
                *gp_inEpReady = 0;
            }
            SET_SHARED_GLOBAL(g_streamChange_sampFreq, NEW_SAMPLE_RATE_HZ);
            SET_SHARED_GLOBAL(g_streamChange_flag, XUA_AUDCTL_SET_SAMPLE_FREQ);
            chkct(c_aud_ctl, XS1_CT_END);
            continue;
        }

        unsafe
        {
            /* Wait for decouple to mark EP as ready to send */
            while(!*gp_inEpReady);
                *gp_inEpReady = 0;

            /* Grab packet length from the global stored in our implemetation of XUD_SetReady_InPtr() */
            length = *gp_inEpLength;
        }

        assert(cmd == CMD_CHECK_RAMP || cmd == CMD_CHECK_RAMP_START_OFFSET || cmd == CMD_CHECK_UNDERFLOW
               || cmd == CMD_SEND_NO_COMPLETION);
        unsafe
        {
#if SUBSLOT_SIZE_BYTES == 3
            volatile unsigned char * unsafe bytes = (volatile unsigned char * unsafe) gp_pktBuffer;
            assert(length > 0 && length % 3 == 0);
            for(int i = 0; i < length; i += 3)
            {
                unsigned expected = cmd == CMD_CHECK_UNDERFLOW ? 0 : ramp_sample(ramp++);
                assert(bytes[i] == ((expected >> 8) & 0xff));
                assert(bytes[i+1] == ((expected >> 16) & 0xff));
                assert(bytes[i+2] == (expected >> 24));
            }
#else
            for(int i = 0; i < length/sizeof(int); i++)
            {
                int checkValue = 0;

                if (cmd != CMD_CHECK_UNDERFLOW)
                {
                    checkValue = ramp;
                }

                if(*(gp_pktBuffer+i) != checkValue)
                {
                    debug_printf("ERR BUFFER_EP: expected %d got %d from %d. cmd %d\n", checkValue, *(gp_pktBuffer+i), (int) (gp_pktBuffer+i), cmd);
                }
                assert(*(gp_pktBuffer+i) == checkValue && msg("Bad value in buffer"));

                ramp += (cmd != CMD_CHECK_UNDERFLOW);
            }
#endif
        }

        if (cmd == CMD_SEND_NO_COMPLETION)
        {
            continue;
        }

        /* Wait some time emulating delay before sending packet */
        t when timerafter(time + 100) :> void;

        /* Sync with decouple thread */
        SET_SHARED_GLOBAL(g_aud_to_host_flag, 1);
    }

    return 0;
}

/* Wrapper for decouple just to save off chanend */
void DecoupleWrapper(chanend c_aud_ctl, chanend c_aud)
{
    asm("stw %0, dp[buffer_aud_ctl_chan]"::"r"(c_aud_ctl));
    XUA_Buffer_Decouple(c_aud);
}

/**
 * Test: Buffer overflow and recovery
 *
 * Sequence:
 * - Write into an empty buffer until it overflows; overflow is handled internally by handle_audio_request().
 * - Verify that overflow handling preserves the expected data (2 latest packets) in the buffer.
 * - Read from the buffer until it underflows (empty).
 * - Repeat the sequence.
 *
 * Transition:
 * empty → overflow → handle overflow → empty → overflow → handle overflow → empty
 *
 * Notes:
 * Run the sequence three times:
 * 1. Start from buffer empty with rdptr = wrptr = start
 * 2. Start from buffer empty with rdptr = wrptr ≠ start
 * 3. Change the sample rate without reopening the stream
 */
int main(void)
{
    chan c_stim_ep;
    chan c_stim_au;
    chan c_aud;

    chan c_aud_ctl;

    par
    {
        on tile[0]:
        {
            par
            {
                Fake_XUA_Buffer_Ep(c_stim_ep, c_aud_ctl);
                DecoupleWrapper(c_aud_ctl, c_aud);
                Fake_XUA_AudioHub(c_aud, c_stim_au);
                stim(c_stim_ep, c_stim_au);
            }
        }
    }

    return 0;
}
