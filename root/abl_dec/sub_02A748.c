__int64 __fastcall sub_2A748(_BYTE *a1, _BYTE *a2)
{
  __int64 v4; // x0
  __int64 v5; // x0
  __int64 v6; // x0
  char v7; // w9
  _BYTE *v8; // x8
  __int64 i; // x10
  _BYTE *v10; // x9
  __int64 v11; // x0
  char v12; // zf
  __int64 v13; // x0

  v4 = sub_2AC24();
  if ( (_BYTE)v4 != 0 )
  {
    v4 = sub_2AC44();
    if ( v4 == 0 )
    {
      v5 = sub_2ACE0();
      v4 = sub_2ACD8(v5, 1630);
    }
  }
  v6 = sub_28568(v4);
  if ( (_BYTE)v6 != 0 )
  {
    v6 = sub_2ACF0();
    if ( v6 == 0 )
      v6 = sub_28594(
             "/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/bootable/bootloader/edk2/MdePkg/Library/BaseLib/String.c",
             1631,
             &loc_4FF48);
  }
  if ( *a2 != 0 )
  {
    do
    {
      v7 = *a1;
      if ( *a1 == 0 )
      {
        a1 = nullptr;
        goto LABEL_19;
      }
      v8 = a1;
      for ( i = 0; v7 != 0 && a2[i] == v7; ++i )
      {
        v10 = &a1[i];
        v7 = v10[1];
      }
      if ( v7 == 0 )
        break;
      ++a1;
    }
    while ( a2[i] != 0 );
    if ( a2[i] != 0 )
      a1 = nullptr;
    else
      a1 = v8;
  }
LABEL_19:
  v11 = sub_2AC10(v6);
  if ( v12 )
    return (__int64)a1;
  v13 = sub_D774(v11);
  return sub_2A828(v13);
}
