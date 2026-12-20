__int64 __fastcall sub_244C(__int64 a1, __int64 a2, __int64 a3, unsigned int a4, _DWORD *a5)
{
  unsigned __int64 v9; // x21
  __int64 v10; // x0
  _DWORD *v12; // x1
  _BYTE v13[32]; // [xsp+18h] [xbp-68h] BYREF
  __int64 v14; // [xsp+38h] [xbp-48h]

  v14 = qword_E000;
  ((void (*)(void))sub_4B8C)();
  if ( (byte_E1F0 & 1) == 0 )
  {
    v9 = 80;
    dword_E158 = -1;
    if ( a5 == nullptr )
      goto LABEL_11;
    goto LABEL_10;
  }
  if ( a4 != 0 && a2 != 0 && a3 != 0 && a5 != nullptr && a4 <= (unsigned __int64)~a3 )
  {
    if ( dword_E158 == 1 )
    {
      v9 = 0;
    }
    else if ( sub_2C14(off_E200, a3, a4, &unk_E258) != 0 )
    {
      v9 = 0;
      dword_E158 = 3;
    }
    else if ( sub_2C24(off_E200, &unk_E228) != 0 )
    {
      v9 = 0;
      dword_E158 = 3;
    }
    else if ( sub_2C40(off_E200, a2, a3, a4, &unk_E258, v13, 32, 2) != 0 )
    {
      v9 = 0;
      dword_E158 = 3;
    }
    else if ( sub_3394(off_E200, v13, 2, &unk_E228, &unk_E258) != 0 )
    {
      dword_E158 = 2;
      v9 = 0;
      if ( ((__int64 (__fastcall *)(void *, _BYTE *, __int64, void *))loc_32A8)(off_E200, v13, 2, &unk_E258) != 0 )
        dword_E158 = 3;
      else
        byte_E1F2 = 1;
    }
    else
    {
      v9 = 0;
      dword_E158 = 0;
    }
    goto LABEL_10;
  }
  v9 = 0x8000000000000002uLL;
  dword_E158 = -1;
  if ( a5 != nullptr )
LABEL_10:
    *a5 = dword_E158;
LABEL_11:
  if ( v9 == 0 )
    byte_E1F1 = 1;
  sub_5214(0x80000000LL, "VB: VerifyImage: Image verification done! boot state is: ");
  switch ( dword_E158 )
  {
    case 0:
      v10 = sub_5214(0x80000000LL, "GREEN\n");
      break;
    case 1:
      v10 = sub_5214(0x80000000LL, "ORANGE\n");
      break;
    case 2:
      v10 = sub_5214(0x80000000LL, "YELLOW\n");
      break;
    case 3:
      v10 = sub_5214(0x80000000LL, "RED\n");
      break;
    default:
      v10 = sub_5214(0x80000000LL, "UNDEFINED\n");
      break;
  }
  if ( a3 != 0 )
  {
    v10 = *(unsigned int *)(a3 + 44);
    dword_E1F8 = *(_DWORD *)(a3 + 44);
  }
  sub_4B8C(v10);
  if ( qword_E000 == v14 )
    return v9;
  sub_10D8(qword_E000);
  if ( (byte_E1F1 & 1) != 0 )
  {
    if ( v12 != nullptr )
    {
      *v12 = dword_E158;
      return 0;
    }
    else
    {
      sub_5214(0x80000000LL, "VB: GetBootState: Invalid input\n");
      return 0x8000000000000002uLL;
    }
  }
  else
  {
    sub_5214(0x80000000LL, "VB: GetBootState: call the API after image verification\n");
    return 80;
  }
}
