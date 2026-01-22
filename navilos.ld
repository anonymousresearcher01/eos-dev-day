ENTRY(vector_start)
SECTIONS
{
	. = 0x0;
	
	
	.text :
	{
		*(vector_start)
		*(.text .rodata)
	}
    
	. = 0x04800000;
	
	.data :
	{
		*(.data)
	}
	.bss :
	{
		*(.bss)
	}
}