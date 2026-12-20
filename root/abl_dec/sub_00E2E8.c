__int64 __fastcall sub_E2E8(__int64 a1)
{
  __int64 v1; // x0
  __int64 v2; // x24
  _QWORD *v3; // x19
  __int64 v4; // x26
  bool v5; // zf
  _DWORD *v6; // x20
  _OWORD *v7; // x22
  _QWORD *v8; // x28
  __int64 v9; // x23
  __int64 v10; // x23
  __int64 v11; // x21
  int v12; // w8
  __int64 result; // x0
  __int64 v14; // x0
  __int64 v15; // x1

  v1 = sub_1370(a1);
  v2 = *(_QWORD *)v1;
  v3 = (_QWORD *)v1;
  *(_QWORD *)v1 -= 3440LL;
  v4 = qword_571A8;
  v5 = dword_571B0 == 3;
  *(_QWORD *)(v2 - 8) = qword_571A8;
  if ( !v5 )
    goto LABEL_39;
  v1 = (*((__int64 (__fastcall **)(__int64 *, _QWORD, __int64))off_6B330 + 40))(qword_55EE0, 0, v2 - 3432);
  if ( v1 < 0 )
    goto LABEL_39;
  v1 = (*(__int64 (**)(void))(*(_QWORD *)(v2 - 3432) + 8LL))();
  if ( v1 < 0 )
    goto LABEL_39;
  if ( (unsigned __int64)(sub_2A398("UFS") + 1) >= 5 )
    sub_2AB8C("AsciiStrLen", 1412);
  v1 = sub_2A56C();
  if ( v1 != 0 )
  {
    if ( (unsigned __int64)(sub_2A398("EMMC") + 1) >= 6 )
      sub_2AB8C("AsciiStrLen", 1412);
    v1 = sub_2A56C();
    if ( v1 == 0 )
    {
      dword_571B0 = 0;
      goto LABEL_39;
    }
    if ( (unsigned __int64)(sub_2A398("NAND") + 1) >= 6 )
      sub_2AB8C("AsciiStrLen", 1412);
    v1 = sub_2A56C();
    if ( v1 == 0 )
    {
      v12 = 2;
      goto LABEL_38;
    }
    v6 = (_DWORD *)(v2 - 3436);
    v7 = (_OWORD *)(v2 - 3424);
    v8 = (_QWORD *)(v2 - 3408);
    *(_DWORD *)(v2 - 3436) = 128;
    *(_QWORD *)(v2 - 3408) = 0;
    *(_OWORD *)(v2 - 3424) = (unsigned __int64)qword_55D30;
    v1 = sub_178E0(256, v2 - 3424, v2 - 3080, v2 - 3436);
    v9 = v1;
    if ( v1 < 0 || *v6 == 0 )
    {
      v1 = sub_286C4(v1);
      if ( (_BYTE)v1 != 0 )
      {
        v1 = sub_286F0(0x80000000LL);
        if ( (_BYTE)v1 != 0 )
          v1 = sub_2824C(0x80000000LL, "Get BlkIohandles failed\n");
      }
    }
    if ( v9 == 0 )
    {
      v12 = 0;
      goto LABEL_38;
    }
    *v6 = 128;
    *v8 = 0;
    *v7 = (unsigned __int64)&dword_55D50;
    v1 = sub_178E0(256, v2 - 3424, v2 - 3080, v2 - 3436);
    v10 = v1;
    if ( v1 < 0 || *v6 == 0 )
    {
      v1 = sub_286C4(v1);
      if ( (_BYTE)v1 != 0 )
      {
        v1 = sub_286F0(0x80000000LL);
        if ( (_BYTE)v1 != 0 )
          v1 = sub_2824C(0x80000000LL, "Get BlkIohandles failed\n");
      }
    }
    if ( v10 != 0 )
    {
      *v6 = 128;
      *v8 = 0;
      *v7 = (unsigned __int64)qword_55D40;
      v1 = sub_178E0(256, v2 - 3424, v2 - 3080, v2 - 3436);
      v11 = v1;
      if ( v1 < 0 || *v6 == 0 )
      {
        v1 = sub_286C4(v1);
        if ( (_BYTE)v1 != 0 )
        {
          v1 = sub_286F0(0x80000000LL);
          if ( (_BYTE)v1 != 0 )
            v1 = sub_2824C(0x80000000LL, "Get BlkIohandles failed\n");
        }
      }
      if ( v11 != 0 )
        v12 = 3;
      else
        v12 = 2;
      goto LABEL_38;
    }
  }
  v12 = 1;
LABEL_38:
  dword_571B0 = v12;
LABEL_39:
  if ( v4 == *(_QWORD *)(v2 - 8) )
  {
    result = (unsigned int)dword_571B0;
    *v3 = v2;
  }
  else
  {
    v14 = sub_D774(v1);
    return sub_E618(v14, v15);
  }
  return result;
}
