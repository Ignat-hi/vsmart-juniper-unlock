__int64 sub_3AD6C()
{
  _QWORD *v0; // x19
  __int64 v1; // x20
  __int64 v2; // x26
  _QWORD *v3; // x0
  __int64 v4; // x9
  __int64 v5; // x27
  __int64 v6; // x0
  int i; // w25
  __int64 v8; // x0
  unsigned __int64 v9; // x1
  int v10; // w8
  __int64 v11; // x0
  __int64 result; // x0
  __int64 v13; // x0

  v2 = *(_QWORD *)sub_3E774();
  v3 = (_QWORD *)sub_3E804();
  *v3 = v2 - 64;
  v5 = *(_QWORD *)(v4 + 424);
  *(_QWORD *)(v2 - 8) = v5;
  if ( v1 != 0 )
  {
    v6 = sub_3E694(v3);
    for ( i = v6; i >= 1; i -= 48 )
    {
      v8 = sub_3E5C4();
      sub_428C4(v8, v9);
      if ( i >= 48 )
        v10 = 48;
      else
        v10 = i;
      sub_2A278(v2 - 60, v1, v10);
      v1 += 48;
      v11 = sub_382D4(v2 - 60);
      v6 = sub_3AE64(v11);
    }
    result = sub_3E788(v6);
  }
  else
  {
    result = sub_38224("invalid data");
  }
  if ( v5 == *(_QWORD *)(v2 - 8) )
  {
    *v0 = v2;
  }
  else
  {
    v13 = sub_D774(result);
    return sub_3AE64(v13);
  }
  return result;
}
