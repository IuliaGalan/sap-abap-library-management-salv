CLASS zcl_iuga_library DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    TYPES ty_role TYPE c LENGTH 1.
    CONSTANTS: BEGIN OF gc_role,
                 student TYPE ty_role VALUE 'S',
                 admin   TYPE ty_role VALUE 'A',
               END OF gc_role.

    METHODS constructor IMPORTING iv_role TYPE ty_role.
    METHODS read_books.
    METHODS display.
    CLASS-METHODS RUN IMPORTING IV_ROLE TYPE TY_ROLE.

  PRIVATE SECTION.
    DATA mv_role  TYPE ty_role.
    DATA mt_books TYPE STANDARD TABLE OF ziuga_lib_book WITH DEFAULT KEY.
    DATA mo_alv   TYPE REF TO cl_salv_table.

    METHODS adjust_columns.
    METHODS prepare_alv.

ENDCLASS.



CLASS ZCL_IUGA_LIBRARY IMPLEMENTATION.


  METHOD adjust_columns.
    DATA(lo_cols) = mo_alv->get_columns( ).
    TRY.
        lo_cols->get_column( 'MANDT' )->set_visible( abap_false ).

        DATA(lo_col) = lo_cols->get_column( 'TITLE' ).
        lo_col->set_short_text( 'Title' ).
        lo_col->set_medium_text( 'Title' ).
        lo_col->set_long_text( 'Title' ).

        lo_col = lo_cols->get_column( 'AUTHOR' ).
        lo_col->set_short_text( 'Author' ).
        lo_col->set_medium_text( 'Author' ).
        lo_col->set_long_text( 'Author' ).

        IF mv_role = gc_role-student.
          lo_cols->get_column( 'TOTAL_QUANTITY' )->set_visible( abap_false ).
          lo_cols->get_column( 'LOCATION' )->set_visible( abap_false ).
        ENDIF.
      CATCH cx_salv_not_found.
    ENDTRY.
  ENDMETHOD.


  METHOD constructor.
    mv_role = iv_role.
  ENDMETHOD.


  METHOD display.
    prepare_alv( ).
    mo_alv->display( ).
  ENDMETHOD.


  METHOD read_books.
    SELECT * FROM ziuga_lib_book
      ORDER BY isbn
      INTO TABLE @mt_books.
  ENDMETHOD.


  METHOD RUN.
    DATA(LO_LIB) = NEW ZCL_IUGA_LIBRARY( IV_ROLE ).
    LO_LIB->READ_BOOKS( ).
    LO_LIB->DISPLAY( ).
  ENDMETHOD.


  METHOD prepare_alv.
    TRY.
        cl_salv_table=>factory(
          IMPORTING r_salv_table = mo_alv
          CHANGING  t_table      = mt_books ).

        mo_alv->get_functions( )->set_all( abap_true ).
        mo_alv->get_columns( )->set_optimize( abap_true ).
        mo_alv->get_display_settings( )->set_striped_pattern( abap_true ).

        adjust_columns( ).
      CATCH cx_salv_msg INTO DATA(lx_msg).
        MESSAGE lx_msg TYPE 'E'.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.
