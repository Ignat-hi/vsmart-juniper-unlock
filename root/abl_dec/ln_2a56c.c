__int64 sub_2A56C()
{
  unsigned __int64 v0; // x19
  char *v1; // x20
  _BYTE *v2; // x21
  __int64 v3; // x0
  __int64 v4; // x2
  __int64 v5; // x0
  __int64 v6; // x0
  __int64 v7; // x0
  __int64 v8; // x0
  char v9; // w0
  bool v10; // zf
  __int64 v11; // x9
  __int64 v12; // x8
  __int64 v13; // x0
  __int64 result; // x0
  __int64 v15; // x0

  v3 = sub_2AD80();
  if ( v4 != 0 )
  {
    v5 = sub_2AD70(v3);
    if ( (_BYTE)v5 != 0 )
    {
      v5 = sub_2A450(v2);
      if ( v5 == 0 )
      {
        v6 = sub_2AD60();
        v5 = sub_2AD58(v6, 1467);
      }
    }
    v7 = sub_28568(v5);
    if ( (_BYTE)v7 != 0 )
    {
      v7 = sub_2AC44();
      if ( v7 == 0 )
      {
        v8 = sub_2AD48();
        v7 = sub_2AD40(v8, 1468);
      }
    }
    v9 = sub_28568(v7);
    if ( v0 > 0xF4240 && v9 != 0 )
      sub_28594(
        "/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/bootable/bootloader/edk2/MdePkg/Library/BaseLib/String.c",
        1471,
        "Length <= _gPcd_FixedAtBuild_PcdMaximumAsciiStringLength");
    while ( 1 )
    {
      v11 = (char)*v2;
      v12 = *v1;
      if ( *v2 == 0 )
        break;
      v10 = v0 >= 2 && (_DWORD)v11 == (_DWORD)v12;
      if ( !v10 )
        break;
      ++v2;
      ++v1;
      --v0;
    }
    v13 = v11 - v12;
  }
  else
  {
    v13 = 0;
  }
  result = sub_2AC10(v13);
  if ( !v10 )
  {
    v15 = sub_D774(result);
    return sub_2A654(v15);
  }
  return result;
}
