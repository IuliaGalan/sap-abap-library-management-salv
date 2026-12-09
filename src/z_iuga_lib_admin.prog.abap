*&---------------------------------------------------------------------*
*& Report Z_IUGA_LIB_ADMIN
*&---------------------------------------------------------------------*
*&
*&---------------------------------------------------------------------*
REPORT Z_IUGA_LIB_ADMIN.

DATA GO_LIB  TYPE REF TO ZCL_IUGA_LIBRARY.
DATA OK_CODE TYPE SY-UCOMM.

START-OF-SELECTION.
  GO_LIB = NEW ZCL_IUGA_LIBRARY( ZCL_IUGA_LIBRARY=>GC_ROLE-ADMIN ).
  GO_LIB->READ_BOOKS( ).
  CALL SCREEN 100.

MODULE STATUS_0100 OUTPUT.
  SET PF-STATUS 'STATUS_0100'.
  SET TITLEBAR 'TITLE_0100'.
  GO_LIB->SHOW_EDITABLE_GRID( 'CC_BOOKS' ).
ENDMODULE.

MODULE USER_COMMAND_0100 INPUT.
  DATA(LV_CODE) = OK_CODE.
  CLEAR OK_CODE.
  CASE LV_CODE.
    WHEN 'BACK' OR 'EXIT' OR 'CANCEL'.
      LEAVE TO SCREEN 0.
  ENDCASE.
ENDMODULE.
