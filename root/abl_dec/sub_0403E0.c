__int64 __fastcall sub_403E0(__int64 a1)
{
  __int64 v1; // x22
  _QWORD *v2; // x0
  __int64 v3; // x24
  _QWORD *v4; // x19
  __int64 v5; // x25
  __int64 v6; // x0
  int v7; // w20
  __int64 v8; // x0
  __int64 v9; // x0
  char v10; // cf
  char v11; // zf
  __int64 v12; // x0
  __int64 result; // x0
  unsigned __int8 *v14; // x0

  v2 = (_QWORD *)sub_1370(a1);
  v3 = *v2;
  v4 = v2;
  *v2 -= 144LL;
  v5 = qword_571A8;
  *(_QWORD *)(v3 - 8) = qword_571A8;
  if ( dword_73850 != 0 )
  {
    v6 = sub_17DA8(v2);
    v7 = v6;
    if ( dword_7384C + dword_73848 < (unsigned int)v6 )
    {
      if ( (unsigned __int8)sub_286C4(v6) != 0 && (unsigned __int8)sub_40598() != 0 )
        sub_2824C(0x80000000LL, "Session expired. current %u time %u expire %u", v7, dword_73848, dword_7384C);
      dword_73850 = 0;
      sub_40590(v3 - 136);
      v8 = sub_41640(v3 - 136, 128, "Session expired. current: %u, time: %u\n", v7, dword_73848);
      sub_40584(v8);
      v9 = sub_40578();
      if ( !v11 & v10 )
        sub_40558(v9);
      v12 = sub_40568();
      if ( !v11 & v10 )
        sub_40548(v12);
      sub_295B4(&byte_72794, v1, v3 - 136, 128);
      dword_73848 = v7;
      dword_7384C = 3600000;
    }
    result = (unsigned int)dword_73850;
  }
  else
  {
    result = 0;
  }
  if ( v5 == *(_QWORD *)(v3 - 8) )
  {
    *v4 = v3;
  }
  else
  {
    v14 = (unsigned __int8 *)sub_D774(result);
    return (unsigned __int16)(*v14 | (v14[1] << 8)) | (v14[2] << 16) & 0xFFFFFF | (v14[3] << 24);
  }
  return result;
}
