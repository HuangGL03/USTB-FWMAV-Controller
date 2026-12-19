/* STM32H743VI, single core, application starts at the first flash sector.
   The symbol names match the ST GCC startup file supplied with this project. */
ENTRY(Reset_Handler)

MEMORY
{
    FLASH  (rx)  : ORIGIN = 0x08000000, LENGTH = 2048K
    DTCM   (rw)  : ORIGIN = 0x20000000, LENGTH = 128K
    AXIRAM (rw)  : ORIGIN = 0x24000000, LENGTH = 512K
}

/* MSP grows down from the top of DTCM. FreeRTOS task stacks live in AXIRAM. */
_estack = ORIGIN(DTCM) + LENGTH(DTCM);
_Min_Heap_Size = 0x200;

SECTIONS
{
    .isr_vector :
    {
        KEEP(*(.isr_vector))
    } > FLASH

    .text :
    {
        *(.text .text.*)
        *(.glue_7 .glue_7t)
        KEEP(*(.init))
        KEEP(*(.fini))
        . = ALIGN(4);
    } > FLASH

    .rodata : { *(.rodata .rodata.*) } > FLASH
    .ARM.extab : { *(.ARM.extab* .gnu.linkonce.armextab.*) } > FLASH
    .ARM.exidx :
    {
        __exidx_start = .;
        *(.ARM.exidx* .gnu.linkonce.armexidx.*)
        __exidx_end = .;
    } > FLASH

    .preinit_array (READONLY) :
    {
        PROVIDE_HIDDEN(__preinit_array_start = .);
        KEEP(*(.preinit_array*))
        PROVIDE_HIDDEN(__preinit_array_end = .);
    } > FLASH

    .init_array (READONLY) :
    {
        PROVIDE_HIDDEN(__init_array_start = .);
        KEEP(*(SORT(.init_array.*)))
        KEEP(*(.init_array))
        PROVIDE_HIDDEN(__init_array_end = .);
    } > FLASH

    .fini_array (READONLY) :
    {
        PROVIDE_HIDDEN(__fini_array_start = .);
        KEEP(*(SORT(.fini_array.*)))
        KEEP(*(.fini_array))
        PROVIDE_HIDDEN(__fini_array_end = .);
    } > FLASH

    /* DMA1/2 cannot access DTCM. Reuse the Keil section names and zero these
       buffers with the rest of .bss in Reset_Handler, without a flash image. */
    .bss (NOLOAD) :
    {
        _sbss = .;
        __bss_start__ = .;
        KEEP(*(.ARM.__at_0x24000000))
        . = ALIGN(32);
        __spi_tx_start = .;
        KEEP(*(.ARM.__at_0x24000200))
        . = ALIGN(32);
        __spi_rx_start = .;
        KEEP(*(.ARM.__at_0x24000220))
        . = ALIGN(32);
        __dma_end = .;
        *(.bss .bss.*)
        *(COMMON)
        . = ALIGN(8);
        _ebss = .;
        __bss_end__ = .;
    } > AXIRAM
    ASSERT(_sbss == 0x24000000 && __spi_tx_start == 0x24000200 &&
           __spi_rx_start == 0x24000220 && __dma_end == 0x24000240,
           "Check USART2 / SPI4 DMA buffer placement")

    .data :
    {
        . = ALIGN(4);
        _sdata = .;
        *(.data .data.*)
        *(.RamFunc .RamFunc.*)
        . = ALIGN(4);
        _edata = .;
    } > AXIRAM AT> FLASH
    _sidata = LOADADDR(.data);

    .heap (NOLOAD) :
    {
        . = ALIGN(8);
        PROVIDE(end = .);
        PROVIDE(_end = .);
        . += _Min_Heap_Size;
    } > AXIRAM

    .ARM.attributes 0 : { *(.ARM.attributes) }
}
