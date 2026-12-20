__int64 __fastcall sub_4073C(__int64 a1)
{
  int v1; // w21
  _QWORD *v2; // x0
  __int64 v3; // x23
  _QWORD *v4; // x19
  const char *v5; // x22
  __int64 v6; // x24
  __int64 v7; // x0
  __int64 v8; // x0
  __int64 result; // x0
  int v10; // w8
  __int64 v11; // x0

  v1 = a1;
  v2 = (_QWORD *)sub_1370(a1);
  v3 = *v2;
  v4 = v2;
  v5 = (const char *)(*v2 - 80LL);
  *v2 -= 144LL;
  v6 = qword_571A8;
  *(_QWORD *)(v3 - 8) = qword_571A8;
  sub_40B90(v5);
  sub_2AA5C("oeminfo", v5);
  *(_QWORD *)(v3 - 112) = 0;
  *(_DWORD *)(v3 - 140) = 1;
  *(_QWORD *)(v3 - 96) = 0;
  *(_QWORD *)(v3 - 88) = v5;
  v7 = sub_178E0(526, v3 - 112, v3 - 136, v3 - 140);
  if ( v7 != 0 )
    goto LABEL_2;
  v10 = *(_DWORD *)(v3 - 140);
  if ( v10 == 0 )
  {
    result = 0x800000000000000CuLL;
    goto LABEL_18;
  }
  if ( v10 == 1 )
  {
LABEL_2:
    v8 = sub_286C4(v7);
    if ( (_BYTE)v8 != 0 )
    {
      v8 = sub_40970();
      if ( (_BYTE)v8 != 0 )
        v8 = sub_2824C(64, "unicodePartition: %s\r\n", v5);
    }
    if ( v1 != 0 )
    {
      if ( (unsigned __int8)sub_286C4(v8) != 0 && (unsigned __int8)sub_40970() != 0 )
        sub_2824C(64, "the index does not exist\r\n");
      result = 1;
    }
    else
    {
      result = (*(__int64 (**)(void))(*(_QWORD *)(v3 - 128) + 24LL))();
    }
  }
  else
  {
    if ( (unsigned __int8)sub_286C4(0) != 0 && (unsigned __int8)sub_40970() != 0 )
      sub_2824C(64, "%s: multiple partitions found.\r\n", "oeminfo_read");
    result = 0x8000000000000001uLL;
  }
LABEL_18:
  if ( v6 == *(_QWORD *)(v3 - 8) )
  {
    *v4 = v3;
  }
  else
  {
    v11 = sub_D774(result);
    return sub_408CC(v11);
  }
  return result;
}
