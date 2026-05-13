lappend auto_path "C:/lscc/diamond/3.14/data/script"
package require tbtemplate_generation

set ::bali::Para(MODNAME) top
set ::bali::Para(PROJECT) FPGA
set ::bali::Para(PACKAGE) {"C:/lscc/diamond/3.14/cae_library/vhdl_packages/vdbs"}
set ::bali::Para(PRIMITIVEFILE) {"C:/lscc/diamond/3.14/cae_library/synthesis/vhdl/machxo2.vhd"}
set ::bali::Para(TFT) {"C:/lscc/diamond/3.14/data/templates/tstbch_f.tft"}
set ::bali::Para(OUTNAME) top_tb
set ::bali::Para(EXT) .vhd
set ::bali::Para(FILELIST) {"C:/Users/nohayla6elhaimed/OneDrive - Cordon group/Documents/01_Testeurs/10-Testeur_generique/BaieTestGenerique/03-SOFTWARE/Pilotage_FPGA/top.vhd=work" }
set ::bali::Para(INCLUDEPATH) {}
puts "set parameters done"
::bali::GenerateTbTemplate
